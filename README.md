# Smart Home Multi-Zone Security (Sky130 & FPGA)

Sistem keamanan rumah pintar multi-zona berbasis **Finite State Machine (FSM) 8-State** dan fusi sensor intrusi dalam SystemVerilog, dengan prototipe FPGA (Cyclone V / DESim 2.4) serta realisasi ASIC menggunakan **LibreLane** pada PDK **SkyWater Sky130A**.

## Fitur Utama
- **8-State FSM (`src/smarthome_core.sv`)**: `S_DISARMED`, `S_EXIT_DELAY`, `S_ARMED_HOME`, `S_ARMED_AWAY`, `S_ENTRY_DELAY`, `S_PRE_ALARM`, `S_FULL_SIREN`, dan `S_TAMPER_LOCK`.
- **Zone Masking & Fusi Sensor**: Mode `HOME` mengabaikan sensor PIR (`4'b1011`), mode `AWAY` memantau semua zona (`4'b1111`), PIR tunggal masuk `S_PRE_ALARM` (anti-false-alarm), sedangkan pintu+PIR atau jendela langsung memicu sirine.
- **Proteksi PIN & Log**: Autentikasi PIN 4-bit (`4'b1010`), pencatatan zona pelanggaran kumulatif (`breach_log`), dan penguncian otomatis setelah 3 kali salah PIN.

## Struktur Direktori
- `src/` — RTL inti portabel (`smarthome_core.sv`, bebas primitif vendor).
- `tb/` — Golden model Python (`golden_model.py`) dan testbench self-checking (`tb_smarthome_core.sv`).
- `fpga/` — Wrapper DE1-SoC (`top_de1soc.sv`), constraint 50 MHz (`de1soc.sdc`), proyek Quartus, dan ringkasan hasil.
- `desim_smarthome/sim/` — Simulasi interaktif board DE1-SoC pada **DESim 2.4** + Questa.
- `librelane/` — Konfigurasi ASIC (`config.json`) serta keluaran akhir (`final/gds/smarthome_core.gds`, `metrics.json`, render).
- `docs/` — Bukti tangkapan layar simulasi, Quartus, DESim, dan KLayout.

## Cara Menjalankan
```bash
# 1. Golden model & Verilator lint
python3 tb/golden_model.py
verilator --lint-only -Wall --top-module smarthome_core src/smarthome_core.sv

# 2. Simulasi RTL (Icarus Verilog)
iverilog -g2012 -o tb/sim.vvp src/smarthome_core.sv tb/tb_smarthome_core.sv && vvp tb/sim.vvp

# 3. Alur ASIC (di dalam nix-shell LibreLane)
librelane librelane/config.json
```

## Ringkasan Hasil
| Target | Alat | Hasil Utama |
| :--- | :--- | :--- |
| **RTL & TB** | Python, Verilator, Icarus | Golden Model `7/7 PASS`, Lint `0` error, TB `13/13 PASS` (`8/8` state) |
| **FPGA** | Quartus Prime 25.1 (Cyclone V) | `143` ALM (`<1%`), `77` reg (`17` core), `Fmax = 155,35 MHz`, `428,56 mW` |
| **ASIC** | LibreLane v3.0.17 (Sky130A) | `320` std cell (`17` FF), Die `77,32 × 88,04 µm`, Setup `+7,4019 ns`, `397,02 µW`, DRC/LVS `0` |

## Tim Pengembang

**Program Studi S1 Teknik Komputer — Fakultas Teknik Elektro — Universitas Telkom, Bandung**

| Nama Mahasiswa | NIM |
| :--- | :--- |
| **Alfahri Suhaimi** | `101032580003` |
| **Josua S Kembaren** | `101032580017` |
| **Jibril Taqy** | `101032580021` |
| **Rizki** | `101032580021` |
---
