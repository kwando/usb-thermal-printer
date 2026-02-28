import escpos/protocol
import gleam/bit_array
import gleam/io

pub fn main() {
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
  print_escpos(
    vendor_id: 0x28E9,
    product_id: 0x0289,
    interface: 0,
    endoint: 0x01,
    timeout_ms: 0,
    data:,
  )
}

pub fn list_usb_report() -> Result(String, String) {
  list_devices_report_text()
}

@external(erlang, "thermal_ffi", "print_escpos")
pub fn print_escpos(
  vendor_id vendor_id: Int,
  product_id product_id: Int,
  interface interface: Int,
  endoint endpoint: Int,
  timeout_ms timeout_ms: Int,
  data data: BitArray,
) -> Result(Nil, String)

@external(erlang, "thermal_ffi", "list_devices_report_text")
fn list_devices_report_text() -> Result(String, String)
