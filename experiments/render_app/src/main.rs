use futures_util::{SinkExt, StreamExt};
use serde::{Deserialize, Serialize};
use tokio::net::TcpListener;
use tokio_websockets::{Error, Message, ServerBuilder};

use std::borrow::Cow;
use std::sync::{Arc, Mutex};

use differential_datalog::api::HDDlog;
use differential_datalog::ddval::{DDValConvert, DDValue};
use differential_datalog::program::config::{Config, ProfilingConfig};
use differential_datalog::program::RelId;
use differential_datalog::program::Update;
use differential_datalog::record::{Record, RelIdentifier, UpdCmd};
use differential_datalog::DeltaMap;
use differential_datalog::{DDlog, DDlogDynamic, DDlogInventory};
use render_ddlog::typedefs::*;
use render_ddlog::Relations;

#[derive(Deserialize, Debug)]
#[serde(tag = "action")]
enum Request {
    Remove { id: String },
    Create(CreationRequest),
}

#[derive(Deserialize, Debug)]
#[serde(tag = "type")]
enum CreationRequest {
    Person {
        first: String,
        last: String,
        email: String,
    },
}

#[derive(Serialize, Debug)]
#[serde(tag = "type")]
enum CreationResponse {
    Person {
        id: String,
        first: String,
        last: String,
        email: String,
    },
}

#[tokio::main]
async fn main() -> Result<(), Error> {
    let config = Config::new().with_timely_workers(1).with_profiling_config(
        ProfilingConfig::SelfProfiling {
            profile_directory: None,
        },
    );

    let hddlog_mut = Arc::new(Mutex::new(
        render_ddlog::run_with_config(config, false).unwrap().0,
    ));

    let db_mut = Arc::new(Mutex::new(DeltaMap::<DDValue>::new()));

    let listener = TcpListener::bind("127.0.0.1:3000").await?;

    loop {
        while let Ok((conn, _)) = listener.accept().await {
            let hddlog_cloned = hddlog_mut.clone();
            let db_cloned = db_mut.clone();

            let mut ws_stream = ServerBuilder::new().accept(conn).await?;

            {
                let mut delta = db_cloned.lock().unwrap();
                let new_phrases = delta.get_rel(Relations::PersonOutput as RelId);

                let mut items = Vec::new();
                for (val, weight) in new_phrases.iter() {
                    let PersonOutput {
                        id,
                        first,
                        last,
                        email,
                    } = PersonOutput::from_ddvalue_ref(val);

                    items.push(CreationResponse::Person {
                        id: id.to_string(),
                        first: first.to_string(),
                        last: last.to_string(),
                        email: email.to_string(),
                    });
                }

                let json = serde_json::to_string(&items).unwrap();
                ws_stream.send(Message::text(json)).await?;
            }

            tokio::spawn(async move {
                while let Some(Ok(msg)) = ws_stream.next().await {
                    if msg.is_text() {
                        let message = msg.as_text().unwrap().to_string();

                        let result = match serde_json::from_str::<Request>(&message) {
                            Ok(Request::Remove { id }) => {
                                let mut hddlog = hddlog_cloned.lock().unwrap();
                                hddlog.transaction_start().unwrap();

                                let updates = vec![Update::DeleteKey {
                                    relid: Relations::PersonInput as RelId,
                                    k: id.into_ddvalue(),
                                }];

                                hddlog.apply_updates(&mut updates.into_iter()).unwrap();

                                let mut delta = hddlog.transaction_commit_dump_changes().unwrap();
                                let new_phrases = delta.get_rel(Relations::PersonOutput as RelId);
                                for (val, weight) in new_phrases.iter() {
                                    let mut db = db_cloned.lock().unwrap();
                                    db.update(Relations::PersonOutput as RelId, val, *weight);
                                }

                                "{\"removed\": true}".into()
                            }
                            Ok(Request::Create(CreationRequest::Person { first, last, email })) => {
                                let mut hddlog = hddlog_cloned.lock().unwrap();
                                hddlog.transaction_start().unwrap();

                                let id = uuid::Uuid::new_v4().to_string();

                                let updates = vec![Update::Insert {
                                    relid: Relations::PersonInput as RelId,
                                    v: PersonInput {
                                        id,
                                        first,
                                        last,
                                        email,
                                    }
                                    .into_ddvalue(),
                                }];

                                hddlog.apply_updates(&mut updates.into_iter()).unwrap();

                                let mut delta = hddlog.transaction_commit_dump_changes().unwrap();
                                let new_phrases = delta.get_rel(Relations::PersonOutput as RelId);

                                let mut result = "{\"error\": \"Malformed Request\"}".to_string();

                                for (val, weight) in new_phrases.iter() {
                                    let PersonOutput {
                                        id,
                                        first,
                                        last,
                                        email,
                                    } = PersonOutput::from_ddvalue_ref(val);

                                    result =
                                        serde_json::to_string(&vec![CreationResponse::Person {
                                            id: id.to_string(),
                                            first: first.to_string(),
                                            last: last.to_string(),
                                            email: email.to_string(),
                                        }])
                                        .unwrap();

                                    let mut db = db_cloned.lock().unwrap();
                                    db.update(Relations::PersonOutput as RelId, val, *weight);
                                }

                                result
                            }
                            _ => "{\"error\": \"Malformed Request\"}".to_string(),
                        };

                        ws_stream.send(Message::text(result)).await?;
                    }
                }

                Ok::<_, Error>(())
            });
        }
    }
}
