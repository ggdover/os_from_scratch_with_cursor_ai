#![no_std]
#![no_main]

use core::arch::{asm, naked_asm};

#[cfg(not(any(feature = "pi3", feature = "pi4")))]
compile_error!("Enable exactly one feature: pi3 or pi4");

#[cfg(all(feature = "pi3", feature = "pi4"))]
compile_error!("Enable exactly one feature: pi3 or pi4");

// ---- Boot / entry ----

#[unsafe(no_mangle)]
#[unsafe(naked)]
pub extern "C" fn _start() -> ! {
    naked_asm!(
        "ldr x0, =__stack_top",
        "mov sp, x0",
        "bl rust_main",
    )
}

#[unsafe(no_mangle)]
extern "C" fn rust_main() -> ! {
    unsafe { zero_bss() };

    uart_init();
    uart_write_str(BANNER);

    loop {
        unsafe { asm!("wfe") };
    }
}

extern "C" {
    static mut __bss_start: u8;
    static mut __bss_end: u8;
    static __stack_top: u8;
}

unsafe fn zero_bss() {
    let mut p = core::ptr::addr_of_mut!(__bss_start);
    let end = core::ptr::addr_of_mut!(__bss_end);
    while p < end {
        p.write_volatile(0);
        p = p.add(1);
    }
}

#[link_section = ".bss.stack"]
#[used]
static mut STACK: [u8; 16 * 1024] = [0; 16 * 1024];

// ---- UART (PL011) ----

#[cfg(feature = "pi3")]
const PERIPHERAL_BASE: usize = 0x3F00_0000;
#[cfg(feature = "pi4")]
const PERIPHERAL_BASE: usize = 0xFE00_0000;

const GPIO_BASE: usize = PERIPHERAL_BASE + 0x200_000;
const UART0_BASE: usize = PERIPHERAL_BASE + 0x201_000;

const GPFSEL1: usize = GPIO_BASE + 0x04;

// Pi 3 pull-up/down registers
#[cfg(feature = "pi3")]
const GPPUD: usize = GPIO_BASE + 0x94;
#[cfg(feature = "pi3")]
const GPPUDCLK0: usize = GPIO_BASE + 0x98;

// Pi 4 pull registers
#[cfg(feature = "pi4")]
const GPPUPPDN0: usize = GPIO_BASE + 0xE4;

const UART_DR: usize = UART0_BASE + 0x00;
const UART_FR: usize = UART0_BASE + 0x18;
const UART_IBRD: usize = UART0_BASE + 0x24;
const UART_FBRD: usize = UART0_BASE + 0x28;
const UART_LCRH: usize = UART0_BASE + 0x2C;
const UART_CR: usize = UART0_BASE + 0x30;
const UART_IMSC: usize = UART0_BASE + 0x38;
const UART_ICR: usize = UART0_BASE + 0x44;

const FR_TXFF: u32 = 1 << 5;

#[cfg(feature = "pi3")]
const BANNER: &str = "[pi3] hello from bare metal\r\n";
#[cfg(feature = "pi4")]
const BANNER: &str = "[pi4] hello from bare metal\r\n";

fn mmio_write(addr: usize, val: u32) {
    unsafe { (addr as *mut u32).write_volatile(val) }
}

fn mmio_read(addr: usize) -> u32 {
    unsafe { (addr as *const u32).read_volatile() }
}

#[cfg(feature = "pi3")]
fn spin_cycles(mut n: usize) {
    while n != 0 {
        unsafe { asm!("nop") };
        n -= 1;
    }
}

fn uart_init() {
    // Disable UART0.
    mmio_write(UART_CR, 0);

    // Map GPIO14/15 to ALT0 (TXD0/RXD0).
    let mut r = mmio_read(GPFSEL1);
    // Clear fsel14 (bits 12-14) and fsel15 (bits 15-17)
    r &= !((0b111 << 12) | (0b111 << 15));
    // Set ALT0 (100)
    r |= (0b100 << 12) | (0b100 << 15);
    mmio_write(GPFSEL1, r);

    // Disable pulls on pins 14 and 15.
    #[cfg(feature = "pi3")]
    {
        mmio_write(GPPUD, 0);
        spin_cycles(150);
        mmio_write(GPPUDCLK0, (1 << 14) | (1 << 15));
        spin_cycles(150);
        mmio_write(GPPUDCLK0, 0);
    }

    #[cfg(feature = "pi4")]
    {
        // Pins 0-15 are in GPPUPPDN0, 2 bits per pin.
        let shift14 = 14 * 2;
        let shift15 = 15 * 2;
        let mut p = mmio_read(GPPUPPDN0);
        p &= !(0b11 << shift14);
        p &= !(0b11 << shift15);
        mmio_write(GPPUPPDN0, p);
    }

    // Clear pending interrupts.
    mmio_write(UART_ICR, 0x7FF);
    // Mask all interrupts.
    mmio_write(UART_IMSC, 0);

    // 115200 baud for UARTCLK=48MHz.
    mmio_write(UART_IBRD, 26);
    mmio_write(UART_FBRD, 3);

    // 8N1, FIFO disabled.
    mmio_write(UART_LCRH, 0b11 << 5);

    // Enable UART, TX, RX.
    mmio_write(UART_CR, (1 << 0) | (1 << 8) | (1 << 9));
}

fn uart_putc(c: u8) {
    while (mmio_read(UART_FR) & FR_TXFF) != 0 {}
    mmio_write(UART_DR, c as u32);
}

fn uart_write_str(s: &str) {
    for b in s.as_bytes() {
        if *b == b'\n' {
            uart_putc(b'\r');
        }
        uart_putc(*b);
    }
}

// ---- Panic ----

#[panic_handler]
fn panic(_info: &core::panic::PanicInfo) -> ! {
    loop {
        unsafe { asm!("wfe") };
    }
}

