import gleam/int
import gleam/io
import gleam/list
import gleam/result
import pprint
import thermal

pub fn main() {
  thermal.list_usb_report()
  |> result.map(io.println)

  io.println(0x0289 |> int.to_string)
  Nil
}

type DeviceReference

type UsbError

@external(erlang, "usb", "get_device_list")
fn list_devices() -> Result(List(DeviceReference), UsbError)

@external(erlang, "usb", "get_device_descriptor")
fn get_device_descriptor(ref: DeviceReference) -> Nil
