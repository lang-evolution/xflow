use futures_util::{SinkExt, StreamExt};
use tokio::net::TcpListener;
use tokio_websockets::{Error, ServerBuilder};

pub async fn listen() -> Result<(), Error> {
    let listener = TcpListener::bind("127.0.0.1:3000").await?;

    loop {
        while let Ok((conn, _)) = listener.accept().await {
            let mut ws_stream = ServerBuilder::new().accept(conn).await?;

            tokio::spawn(async move {
                while let Some(Ok(msg)) = ws_stream.next().await {
                    if msg.is_text() || msg.is_binary() {
                        ws_stream.send(msg).await?;
                    }
                }

                Ok::<_, Error>(())
            });
        }
    }
}
