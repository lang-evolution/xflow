// mod ddlog;
mod ws;

#[tokio::main]
async fn main() -> Result<(), tokio_websockets::Error> {
    // ddlog::run_ddlog().unwrap();

    ws::listen().await?;

    Ok(())
}
