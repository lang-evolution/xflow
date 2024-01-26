mod ddlog;
mod ws;

#[tokio::main]
async fn main() -> Result<(), tokio_websockets::Error> {
    ws::listen(|text_input| ddlog::run_ddlog(text_input).unwrap()).await?;

    Ok(())
}
