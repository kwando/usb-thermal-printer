#!/usr/bin/env python3
"""
Virtual Serial Port for USB POS Printer
Creates a PTY that forwards to the GEZHI USB printer

Usage:
1. Run: python3 /tmp/vserial.py
2. Note the PTY path (e.g., /dev/ttys013)
3. Your library can now use that path as a serial port
4. Press Ctrl+C to stop
"""

import os
import sys
import select
import pty
import time
import usb.core
import usb.util

VENDOR_ID = 0x28E9
PRODUCT_ID = 0x0289
OUT_EP = 0x01


def find_and_init_printer():
    """Find and initialize the printer, handling USB address changes"""
    device = None
    for _ in range(3):
        device = usb.core.find(idVendor=VENDOR_ID, idProduct=PRODUCT_ID)
        if device is not None:
            break
        time.sleep(0.2)
    
    if device is None:
        return None
    
    try:
        device.set_configuration()
    except usb.core.USBError:
        pass
    
    try:
        if device.is_kernel_driver_active(0):
            device.detach_kernel_driver(0)
    except usb.core.USBError:
        pass
    
    try:
        usb.util.claim_interface(device, 0)
    except usb.core.USBError:
        pass
    
    return device


def main():
    print("Creating PTY...", flush=True)
    master_fd, slave_fd = pty.openpty()
    slave_name = os.ttyname(slave_fd)
    print(f"Virtual serial port: {slave_name}", flush=True)
    print(f"Use this path in your serial library: {slave_name}", flush=True)
    print("", flush=True)
    
    print("Looking for printer...", flush=True)
    device = find_and_init_printer()
    
    if device is None:
        print("ERROR: Printer not found!", file=sys.stderr)
        os.close(master_fd)
        os.close(slave_fd)
        sys.exit(1)
    
    print("Printer connected!", flush=True)
    print("", flush=True)
    print("Forwarding data... (press Ctrl+C to stop)", flush=True)
    
    reconnect_count = 0
    while True:
        try:
            readable, _, _ = select.select([master_fd], [], [], 0.5)
            if master_fd in readable:
                try:
                    data = os.read(master_fd, 1024)
                    if data:
                        try:
                            device.write(OUT_EP, data, 0)
                        except usb.core.USBError:
                            print("Printer disconnected, reconnecting...", file=sys.stderr)
                            device = find_and_init_printer()
                            if device is None:
                                print("Could not reconnect!", file=sys.stderr)
                                break
                except OSError:
                    break
        except KeyboardInterrupt:
            print("\nStopping...", flush=True)
            break
        except Exception as e:
            print(f"Error: {e}", file=sys.stderr)
            break
    
    os.close(master_fd)
    os.close(slave_fd)
    if device:
        try:
            usb.util.release_interface(device, 0)
        except:
            pass
    print("Done.", flush=True)


if __name__ == "__main__":
    main()
