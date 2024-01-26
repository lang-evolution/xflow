use futures_util::{SinkExt, StreamExt};
use tokio::net::TcpListener;
use tokio_websockets::{Error, Message, ServerBuilder};

pub async fn listen() -> Result<(), Error> {
    let listener = TcpListener::bind("127.0.0.1:3000").await?;

    loop {
        while let Ok((conn, _)) = listener.accept().await {
            let mut ws_stream = ServerBuilder::new().accept(conn).await?;

            ws_stream.send(Message::text("welcome".to_string())).await?;

            tokio::spawn(async move {
                while let Some(Ok(msg)) = ws_stream.next().await {
                    if msg.is_text() {
                        ws_stream
                            .send(Message::text(
                                msg.as_text().unwrap().to_string() + " - echoing",
                            ))
                            .await?;
                    }
                }

                Ok::<_, Error>(())
            });
        }
    }
}
