import gleam/int
import gleam/io
import gleam/list
import gleam/result
import pprint
import thermal

pub fn main() {
  thermal.list_usb_report()
  |> result.map(io.println)
}
