import escpos/protocol
import gleam/bit_array
import gleam/io

pub fn main() {
  case list_usb_devices() {
    Ok(devices) -> io.println("USB devices: " <> devices)
    Error(reason) -> io.println("Could not list USB devices: " <> reason)
  }

  case list_usb_devices_with_names() {
    Ok(devices) -> io.println("USB devices with names: " <> devices)
    Error(reason) -> io.println("Could not list USB device names: " <> reason)
  }

  case list_likely_printers() {
    Ok(printers) -> io.println("Likely printers: " <> printers)
    Error(reason) -> io.println("Could not list likely printers: " <> reason)
  }

  case list_usb_report() {
    Ok(report) -> io.println("USB report:\n" <> report)
    Error(reason) -> io.println("Could not build USB report: " <> reason)
  }

  let payload =
    protocol.init
    |> bit_array.append(bit_array.from_string("Hello from Gleam over USB"))
    |> bit_array.append(protocol.lf)
    |> bit_array.append(protocol.cut(protocol.Full))

  case print_default(payload) {
    Ok(_) -> io.println("Printed successfully")
    Error(reason) -> io.println("USB print failed: " <> reason)
  }
}

pub fn print_default(data: BitArray) -> Result(Nil, String) {
  print_escpos(0x28E9, 0x0289, 0, 0x01, 0, data)
}

pub fn list_usb_devices() -> Result(String, String) {
  list_devices_text()
}

pub fn list_usb_devices_with_names() -> Result(String, String) {
  list_devices_with_names_text()
}

pub fn list_likely_printers() -> Result(String, String) {
  list_likely_printers_text()
}

pub fn list_usb_report() -> Result(String, String) {
  list_devices_report_text()
}

@external(erlang, "thermal_ffi", "print_escpos")
pub fn print_escpos(
  vendor_id: Int,
  product_id: Int,
  interface: Int,
  endpoint: Int,
  timeout_ms: Int,
  data: BitArray,
) -> Result(Nil, String)

@external(erlang, "thermal_ffi", "list_devices_text")
fn list_devices_text() -> Result(String, String)

@external(erlang, "thermal_ffi", "list_devices_with_names_text")
fn list_devices_with_names_text() -> Result(String, String)

@external(erlang, "thermal_ffi", "list_likely_printers_text")
fn list_likely_printers_text() -> Result(String, String)

@external(erlang, "thermal_ffi", "list_devices_report_text")
fn list_devices_report_text() -> Result(String, String)
