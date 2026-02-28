#!/usr/bin/env python3
"""
GEZHI Micro-POS Printer ESC/POS Driver
Vendor ID: 0x28EB (10473)
Product ID: 0x0289 (649)
"""

import usb.core
import usb.util
import sys

VENDOR_ID = 0x28E9
PRODUCT_ID = 0x0289

IN_EP = 0x81
OUT_EP = 0x01

ESC = 0x1B
GS = 0x1D

class POSPrinter:
    def __init__(self):
        self.device = None
        self._find_printer()
    
    def _find_printer(self):
        self.device = usb.core.find(idVendor=VENDOR_ID, idProduct=PRODUCT_ID)
        if self.device is None:
            raise ValueError("Printer not found. Is it connected?")
        
        if self.device.is_kernel_driver_active(0):
            self.device.detach_kernel_driver(0)
        
        self.device.set_configuration()
        usb.util.claim_interface(self.device, 0)
    
    def raw(self, data: bytes):
        self.device.write(OUT_EP, data, 0)
    
    def text(self, text: str):
        self.raw(text.encode('utf-8'))
    
    def newline(self):
        self.raw(b'\n')
    
    def initialize(self):
        self.raw(bytes([ESC, 0x40]))
    
    def cut(self, partial: bool = False):
        if partial:
            self.raw(bytes([GS, 0x56, 0x01]))
        else:
            self.raw(bytes([GS, 0x56, 0x00]))
    
    def bold(self, on: bool = True):
        self.raw(bytes([ESC, 0x45, 0x01 if on else 0x00]))
    
    def underline(self, on: bool = True):
        self.raw(bytes([ESC, 0x2D, 0x01 if on else 0x00]))
    
    def align_left(self):
        self.raw(bytes([ESC, 0x61, 0x00]))
    
    def align_center(self):
        self.raw(bytes([ESC, 0x61, 0x01]))
    
    def align_right(self):
        self.raw(bytes([ESC, 0x61, 0x02]))
    
    def double_height(self, on: bool = True):
        self.raw(bytes([GS, 0x21, 0x01 if on else 0x00]))
    
    def double_width(self, on: bool = True):
        self.raw(bytes([GS, 0x21, 0x02 if on else 0x00]))
    
    def double_height_width(self, on: bool = True):
        self.raw(bytes([GS, 0x21, 0x03 if on else 0x00]))
    
    def line_spacing(self, dots: int = 30):
        self.raw(bytes([ESC, 0x33, dots]))
    
    def default_line_spacing(self):
        self.raw(bytes([ESC, 0x32]))
    
    def close(self):
        if self.device:
            usb.util.release_interface(self.device, 0)
            self.device.attach_kernel_driver(0)
    
    def __enter__(self):
        return self
    
    def __exit__(self, exc_type, exc_val, exc_tb):
        self.close()


def print_receipt():
    with POSPrinter() as p:
        p.initialize()
        p.align_center()
        p.double_height_width(True)
        p.text("MY STORE")
        p.double_height_width(False)
        p.newline()
        
        p.default_line_spacing()
        p.align_left()
        p.text("123 Main Street")
        p.newline()
        p.text("City, State 12345")
        p.newline()
        p.newline()
        
        p.text("-" * 32)
        p.newline()
        
        p.bold(True)
        p.text("Item 1............$10.00")
        p.newline()
        p.text("Item 2............$25.50")
        p.newline()
        p.bold(False)
        
        p.text("-" * 32)
        p.newline()
        
        p.align_right()
        p.text("Subtotal:        $35.50")
        p.newline()
        p.text("Tax:              $3.00")
        p.newline()
        p.bold(True)
        p.text("TOTAL:           $38.50")
        p.newline()
        p.bold(False)
        
        p.align_center()
        p.newline()
        p.text("Thank you!")
        p.newline()
        p.newline()
        p.newline()
        
        p.cut(partial=True)


if __name__ == "__main__":
    try:
        print_receipt()
        print("Receipt printed successfully!")
    except Exception as e:
        print(f"Error: {e}", file=sys.stderr)
        sys.exit(1)
