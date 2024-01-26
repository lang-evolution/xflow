use std::borrow::Cow;

use differential_datalog::api::HDDlog;
use differential_datalog::ddval::{DDValConvert, DDValue};
use differential_datalog::program::config::{Config, ProfilingConfig};
use differential_datalog::program::RelId;
use differential_datalog::program::Update;
use differential_datalog::record::{Record, RelIdentifier, UpdCmd};
use differential_datalog::DeltaMap;
use differential_datalog::{DDlog, DDlogDynamic, DDlogInventory};
use hello_world_ddlog::typedefs::*;
use hello_world_ddlog::Relations;

pub fn run_ddlog() -> Result<(), String> {
    let config = Config::new().with_timely_workers(1).with_profiling_config(
        ProfilingConfig::SelfProfiling {
            profile_directory: None,
        },
    );

    let (hddlog, init_state) = hello_world_ddlog::run_with_config(config, false)?;

    println!("Initial state");
    dump_delta(&hddlog, &init_state);

    hddlog.transaction_start()?;

    let updates = vec![
        Update::Insert {
            relid: Relations::Word1 as RelId,
            v: Word1 {
                word: "foo".to_string(),
                cat: Category::CategoryOther,
            }
            .into_ddvalue(),
        },
        Update::Insert {
            relid: Relations::Word2 as RelId,
            v: Word2 {
                word: "bar".to_string(),
                cat: Category::CategoryOther,
            }
            .into_ddvalue(),
        },
    ];

    hddlog.apply_updates(&mut updates.into_iter())?;

    let mut delta = hddlog.transaction_commit_dump_changes()?;

    println!("After transaction 1");
    dump_delta(&hddlog, &delta);

    let new_phrases = delta.get_rel(Relations::Phrases as RelId);

    for (val, _weight) in new_phrases.iter() {
        let phrase: &Phrases = Phrases::from_ddvalue_ref(val);
        println!("New Phrase {}", phrase.phrase);
    }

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
