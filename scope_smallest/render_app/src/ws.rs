use futures_util::{SinkExt, StreamExt};
use tokio::net::TcpListener;
use tokio_websockets::{Error, Message, ServerBuilder};

pub async fn listen(get_output: fn(String) -> String) -> Result<(), Error> {
    let listener = TcpListener::bind("127.0.0.1:3000").await?;

    loop {
        while let Ok((conn, _)) = listener.accept().await {
            let mut ws_stream = ServerBuilder::new().accept(conn).await?;

            tokio::spawn(async move {
                while let Some(Ok(msg)) = ws_stream.next().await {
                    if msg.is_text() {
                        ws_stream
                            .send(Message::text(get_output(
                                msg.as_text().unwrap().to_string(),
                            )))
                            .await?;
                    }
                }

                Ok::<_, Error>(())
            });
        }
    }
}
