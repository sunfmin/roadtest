///|
/// `device`: registers, lists, forgets or checks devices.
async fn answer_device(world : World, verb : @core.DeviceVerb) -> @core.Answer {
  match verb {
    Add(name~, platform~, tier~, reach~, address~, password_command~, dry_run~) => {
      let device = match
        @device.Device::new(
          name~,
          platform~,
          tier~,
          reach~,
          address~,
          password_command~,
        ) {
        Ok(device) => device
        Err(faults) =>
          return @core.Answer::refuse_all(
            faults.map(fault => {
              code: @core.Refusal::Usage,
              message: fault.0,
              fix: fault.1,
            }),
          )
      }
      // Raised in the transaction it would read as the store's failure.
      let (free, changed) = world.store.write(dry_run~, tx => {
        match device_row(tx, name) {
          Some((there, _)) => there == device
          None => {
            add_device(tx, device)
            true
          }
        }
      })
      if !free {
        refuse(
          DeviceExists,
          "`\{name}` is registered already, and not like this",
          "run `\{@core.binary} device list` to see how; what it is registered as is its person's to change",
        )
      }
      DeviceSet(
        device~,
        changed~,
        undo=if changed {
          ["\{@core.binary} device remove \{name}"]
        } else {
          []
        },
      )
    }
    List => {
      let (devices, cursor) = world.store.read(tx => {
        (device_rows(tx), tx.cursor())
      })
      Devices(devices=FixedArray::from_array(devices), cursor~)
    }
    Remove(name~, dry_run~) => {
      let device = world.registered(name)
      let (free, changed) = world.store.write(dry_run~, tx => {
        let free = open_undos(tx, Some(name)).is_empty()
        if free {
          remove_device(tx, device)
        }
        free
      })
      if !free {
        refuse(
          UndoOpen,
          "`\{name}` is not as it was: it has open undos",
          "run `\{@core.binary} undo all --device \{name}`, then the command again",
        )
      }
      DeviceSet(
        device~,
        changed~,
        undo=if changed { [device.add_command(@core.binary)] } else { [] },
      )
    }
    Check(name~) => {
      let device = world.device(name, Read)
      try
        world.must(
          device,
          ["/usr/bin/sw_vers", "-productVersion"],
          what="reading its version of macOS",
          limit=10,
        )
      catch {
        Refuse(Refused(faults~, ..)) if faults.length() > 0 &&
          faults[0].code is (Unreachable | Failed) =>
          DeviceChecked(
            name~,
            answers=false,
            system=None,
            why=Some(faults[0].message),
          )
        error => raise error
      } noraise {
        version =>
          DeviceChecked(
            name~,
            answers=true,
            system=Some("macOS \{version.trim()}"),
            why=None,
          )
      }
    }
  }
}
