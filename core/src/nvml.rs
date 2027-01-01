// The NVIDIA library, opened only if it is there. No extra process and nothing linked in.
use std::ffi::{CStr, c_char, c_int, c_uint, c_ulonglong, c_void};

type Dev = *mut c_void;
#[repr(C)]
struct Rates { gpu: c_uint, memory: c_uint }
#[repr(C)]
struct Memory { version: c_uint, total: c_ulonglong, reserved: c_ulonglong, free: c_ulonglong, used: c_ulonglong }

#[derive(Clone, Default, PartialEq, Debug)]
pub struct Card { pub name: String, pub usage: f64, pub temp: f64, pub used: f64, pub total: f64, pub power: f64, pub clock: f64, pub fan: f64 }

pub struct Nvml {
    lib: *mut c_void,
}

/// An open library holds some 20 MB: who reads only now and then opens it again each time.
impl Drop for Nvml {
    fn drop(&mut self) {
        if let Some(p) = self.sym(c"nvmlShutdown") {
            let f: extern "C" fn() -> c_int = unsafe { std::mem::transmute(p) };
            f();
        }
        unsafe { libc::dlclose(self.lib) };
    }
}

impl Nvml {
    pub fn open(library: &str) -> Option<Nvml> {
        unsafe {
            let lib = libc::dlopen(crate::util::cpath(library.as_ref()).as_ptr(), libc::RTLD_LAZY | libc::RTLD_LOCAL);
            if lib.is_null() {
                return None;
            }
            let n = Nvml { lib };
            let init: extern "C" fn() -> c_int = std::mem::transmute(n.sym(c"nvmlInit_v2")?);
            (init() == 0).then_some(n)
        }
    }

    fn sym(&self, name: &CStr) -> Option<*mut c_void> {
        let p = unsafe { libc::dlsym(self.lib, name.as_ptr()) };
        (!p.is_null()).then_some(p)
    }

    /// One number of the card; what it does not offer counts as zero.
    fn number(&self, name: &CStr, dev: Dev) -> f64 {
        let mut v: c_uint = 0;
        match self.sym(name) {
            Some(p) => {
                let f: extern "C" fn(Dev, *mut c_uint) -> c_int = unsafe { std::mem::transmute(p) };
                if f(dev, &mut v) == 0 { v as f64 } else { 0.0 }
            }
            None => 0.0,
        }
    }

    fn kind(&self, name: &CStr, dev: Dev, kind: c_int) -> f64 {
        let mut v: c_uint = 0;
        match self.sym(name) {
            Some(p) => {
                let f: extern "C" fn(Dev, c_int, *mut c_uint) -> c_int = unsafe { std::mem::transmute(p) };
                if f(dev, kind, &mut v) == 0 { v as f64 } else { 0.0 }
            }
            None => 0.0,
        }
    }

    /// The last card of the machine, as before.
    pub fn read(&self) -> Option<Card> {
        unsafe {
            let count: extern "C" fn(*mut c_uint) -> c_int = std::mem::transmute(self.sym(c"nvmlDeviceGetCount_v2")?);
            let at: extern "C" fn(c_uint, *mut Dev) -> c_int = std::mem::transmute(self.sym(c"nvmlDeviceGetHandleByIndex_v2")?);
            let mut n = 0;
            let mut dev: Dev = std::ptr::null_mut();
            if count(&mut n) != 0 || n == 0 || at(n - 1, &mut dev) != 0 {
                return None;
            }
            let mut card = Card::default();
            let mut name = [0 as c_char; 96];
            let get: extern "C" fn(Dev, *mut c_char, c_uint) -> c_int = std::mem::transmute(self.sym(c"nvmlDeviceGetName")?);
            if get(dev, name.as_mut_ptr(), 96) == 0 {
                card.name = CStr::from_ptr(name.as_ptr()).to_string_lossy().trim().to_string();
            }
            let mut rates = Rates { gpu: 0, memory: 0 };
            let get: extern "C" fn(Dev, *mut Rates) -> c_int = std::mem::transmute(self.sym(c"nvmlDeviceGetUtilizationRates")?);
            if get(dev, &mut rates) == 0 {
                card.usage = rates.gpu as f64;
            }
            // Version 2 leaves out what the driver keeps for itself, as nvidia-smi does.
            let mut mem = Memory { version: std::mem::size_of::<Memory>() as c_uint | 2 << 24, total: 0, reserved: 0, free: 0, used: 0 };
            if let Some(p) = self.sym(c"nvmlDeviceGetMemoryInfo_v2") {
                let get: extern "C" fn(Dev, *mut Memory) -> c_int = std::mem::transmute(p);
                if get(dev, &mut mem) == 0 {
                    card.used = (mem.used >> 20) as f64;
                    card.total = (mem.total >> 20) as f64;
                }
            }
            card.temp = self.kind(c"nvmlDeviceGetTemperature", dev, 0);
            card.clock = self.kind(c"nvmlDeviceGetClockInfo", dev, 0);
            card.power = (self.number(c"nvmlDeviceGetPowerUsage", dev) / 10.0).round() / 100.0;
            card.fan = self.number(c"nvmlDeviceGetFanSpeed", dev);
            Some(card)
        }
    }
}
