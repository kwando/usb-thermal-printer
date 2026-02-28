import gleam/io
import gleam/result
import thermal

pub fn main() {
  thermal.list_usb_report()
  |> result.map(io.println)
}
