# Thermal Printer Project

Utilities for working with USB thermal receipt printers (ESC/POS compatible).

## Project Overview

This project provides tools to interface with USB thermal printers:

- **`thermal/`** - A Gleam library for sending ESC/POS commands directly to USB thermal printers
- **`vserial.py`** - A Python utility that creates a virtual serial port (PTY) to bridge serial data to a USB printer

Both tools target the GEZHI USB thermal printer (VID: `0x28E9`, PID: `0x0289`).

---

## thermal (Gleam Library)

A Gleam library for printing to ESC/POS-compatible USB thermal printers on Erlang/Elixir targets.

### Installation

```sh
gleam add thermal
```

### Usage

```gleam
import thermal
import escpos

pub fn main() {
  let buffer =
    escpos.new()
    |> escpos.bold(True)
    |> escpos.writeln("Hello, Thermal Printer!")
    |> escpos.new_line()

  thermal.print_escpos(
    vendor_id: 0x28E9,
    product_id: 0x0289,
    interface: 0,
    endoint: 0x01,
    timeout_ms: 5000,
    data: buffer.data,
  )
}
```

### API

#### `print_escpos`

Sends raw ESC/POS bytes directly to a USB printer.

| Parameter | Type | Description |
|-----------|------|-------------|
| `vendor_id` | Int | USB vendor ID (e.g., `0x28E9`) |
| `product_id` | Int | USB product ID (e.g., `0x0289`) |
| `interface` | Int | USB interface number (typically `0`) |
| `endpoint` | Int | Bulk OUT endpoint address (typically `0x01`) |
| `timeout_ms` | Int | Write timeout in milliseconds (`0` = no timeout) |
| `data` | BitArray | Raw ESC/POS command bytes |

Returns `Result(Nil, String)`.

#### `list_usb_report`

Returns a human-readable USB diagnostics report including:
- Detected USB devices
- Descriptor details
- Interface/endpoint layout
- Manufacturer/product/serial strings

Useful for discovering correct VID/PID values for your printer.

---

## vserial.py (Virtual Serial Port)

A Python utility that creates a PTY (pseudo-terminal) to bridge serial communication to a USB thermal printer. Useful when you have a library that only supports serial ports but need to print to a USB printer.

### Requirements

```sh
pip install pyusb
```

### Usage

```sh
python3 vserial.py
```

Output:
```
Creating PTY...
Virtual serial port: /dev/ttys013
Use this path in your serial library: /dev/ttys013

Looking for printer...
Printer connected!

Forwarding data... (press Ctrl+C to stop)
```

### How It Works

1. Creates a PTY pair (master/slave)
2. Prints the slave device path (e.g., `/dev/ttys013`)
3. Finds and claims the USB printer
4. Forwards all data written to the PTY to the USB printer
5. Auto-reconnects if the printer is disconnected

### Integration

Any library that can write to a serial port can now print to your USB thermal printer:

```python
import serial

ser = serial.Serial('/dev/ttys013', 9600)
ser.write(b'\x1b\x61\x01Hello!\x0a')  # Center align + text + newline
ser.close()
```

---

## Finding Your Printer's VID/PID

### Option 1: Use `thermal` Gleam Library

```gleam
import thermal

pub fn main() {
  case thermal.list_usb_report() {
    Ok(report) -> io.println(report)
    Error(e) -> io.println("Error: " <> e)
  }
}
```

### Option 2: Use `lsusb` (Linux/macOS)

```sh
# macOS
system_profiler SPUSBDataType | grep -A5 "USB"

# Linux
lsusb
```

### Option 3: Check Printer Documentation

The GEZHI USB thermal printer uses:
- **Vendor ID**: `0x28E9`
- **Product ID**: `0x0289`

---

## Development

```sh
cd thermal
gleam run   # Run the project
gleam test  # Run the tests
```

---

## License

MIT
