use std::borrow::Cow;

use hello_world_ddlog::Relations;
use differential_datalog::api::HDDlog;
use differential_datalog::{DDlog, DDlogDynamic, DDlogInventory};
use differential_datalog::program::config::{Config, ProfilingConfig};
use differential_datalog::DeltaMap;
use differential_datalog::ddval::{DDValConvert, DDValue};
use differential_datalog::record::{Record, RelIdentifier, UpdCmd};

fn main() {
    println!("Hello, world!");
}
