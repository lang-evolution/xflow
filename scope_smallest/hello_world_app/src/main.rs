use std::borrow::Cow;

use differential_datalog::api::HDDlog;
use differential_datalog::ddval::{DDValConvert, DDValue};
use differential_datalog::program::config::{Config, ProfilingConfig};
use differential_datalog::record::{Record, RelIdentifier, UpdCmd};
use differential_datalog::DeltaMap;
use differential_datalog::{DDlog, DDlogDynamic, DDlogInventory};
use hello_world_ddlog::Relations;

fn main() -> Result<(), String> {
    let config = Config::new().with_timely_workers(1).with_profiling_config(
        ProfilingConfig::SelfProfiling {
            profile_directory: None,
        },
    );

    let (hddlog, init_state) = hello_world_ddlog::run_with_config(config, false)?;

    println!("Initial state");
    dump_delta(&hddlog, &init_state);

    Ok(())
}

fn dump_delta(ddlog: &HDDlog, delta: &DeltaMap<DDValue>) {
    for (rel, changes) in delta.iter() {
        println!(
            "Changes to relation {}",
            ddlog.inventory.get_table_name(*rel).unwrap()
        );

        for (val, weight) in changes.iter() {
            println!("{} {:+}", val, weight);
        }
    }
}
