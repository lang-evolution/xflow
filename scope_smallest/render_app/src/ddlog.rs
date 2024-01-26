use std::borrow::Cow;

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

pub fn run_ddlog(text_input: String) -> Result<String, String> {
    let config = Config::new().with_timely_workers(1).with_profiling_config(
        ProfilingConfig::SelfProfiling {
            profile_directory: None,
        },
    );

    let (hddlog, init_state) = render_ddlog::run_with_config(config, false)?;

    println!("Initial state");
    dump_delta(&hddlog, &init_state);

    hddlog.transaction_start()?;

    let updates = vec![Update::Insert {
        relid: Relations::TextInput as RelId,
        v: TextInput {
            text: text_input,
        }
        .into_ddvalue(),
    }];

    hddlog.apply_updates(&mut updates.into_iter())?;

    let mut delta = hddlog.transaction_commit_dump_changes()?;

    println!("After transaction 1");
    dump_delta(&hddlog, &delta);

    let new_phrases = delta.get_rel(Relations::TextOutput as RelId);

    for (val, _weight) in new_phrases.iter() {
        let text_output: &TextOutput = TextOutput::from_ddvalue_ref(val);
        return Ok(text_output.text.to_string());
    }

    // Ok(())
    Err("no output found".to_string())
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
