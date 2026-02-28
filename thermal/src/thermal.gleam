import escpos
import escpos/printer
import gleam/io

pub fn main() {
  let assert Ok(device) = printer.device("/dev/ttys014")

  let assert Ok(_) =
    escpos.new()
    |> escpos.writeln("Hello from gleam on OS X")
    |> escpos.cut()
    |> printer.print(device)

  echo list_devices()

  io.println("done")
}

type UsbError

type UsbDevice

@external(erlang, "usb", "get_device_list")
fn list_devices() -> Result(List(UsbDevice), UsbError)
