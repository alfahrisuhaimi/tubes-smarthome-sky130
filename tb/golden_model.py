# ============================================================================
# File        : tb/golden_model.py
# Project     : Smart Home Multi-Zone Security Controller (Kelompok 8 - ACK3DAB3)
# Description : Golden Reference Model Python untuk memverifikasi smarthome_core
# ============================================================================

class SmartHomeGoldenModel:
    S_DISARMED    = 0
    S_EXIT_DELAY  = 1
    S_ARMED_HOME  = 2
    S_ARMED_AWAY  = 3
    S_ENTRY_DELAY = 4
    S_PRE_ALARM   = 5
    S_FULL_SIREN  = 6
    S_TAMPER_LOCK = 7

    STATE_NAMES = {
        0: "S_DISARMED",
        1: "S_EXIT_DELAY",
        2: "S_ARMED_HOME",
        3: "S_ARMED_AWAY",
        4: "S_ENTRY_DELAY",
        5: "S_PRE_ALARM",
        6: "S_FULL_SIREN",
        7: "S_TAMPER_LOCK",
    }

    def __init__(self, valid_pin=0b1010, exit_ticks=2, entry_ticks=2, pre_ticks=2):
        self.valid_pin = valid_pin
        self.exit_ticks = exit_ticks
        self.entry_ticks = entry_ticks
        self.pre_ticks = pre_ticks
        self.reset()

    def reset(self):
        self.state = self.S_DISARMED
        self.mode_reg = 0
        self.timer_val = 0
        self.breach_log = 0
        self.retry_left = 3
        self.err_flag = 0
        self.arm_d = 0
        self.disarm_d = 0
        return self.outputs()

    def outputs(self):
        door_lock = int(self.state in (
            self.S_ARMED_HOME, self.S_ARMED_AWAY, self.S_ENTRY_DELAY,
            self.S_PRE_ALARM, self.S_FULL_SIREN, self.S_TAMPER_LOCK
        ))
        warn_led = int(self.state in (
            self.S_EXIT_DELAY, self.S_ENTRY_DELAY, self.S_PRE_ALARM
        ))
        siren_en = int(self.state in (self.S_FULL_SIREN, self.S_TAMPER_LOCK))
        return {
            "state": self.state,
            "state_name": self.STATE_NAMES[self.state],
            "siren_en": siren_en,
            "warn_led": warn_led,
            "door_lock": door_lock,
            "err_flag": self.err_flag,
            "timer_val": self.timer_val,
            "breach_log": self.breach_log,
            "retry_left": self.retry_left,
        }

    def _wrong_pin(self):
        self.err_flag = 1
        if self.retry_left <= 1:
            self.retry_left = 0
            self.state = self.S_TAMPER_LOCK
        else:
            self.retry_left -= 1

    def _disarm_ok(self):
        self.state = self.S_DISARMED
        self.timer_val = 0
        self.breach_log = 0
        self.retry_left = 3
        self.err_flag = 0

    def step(self, tick_en=1, pin_in=0, arm_mode=0, arm_btn=0, disarm_btn=0, panic_btn=0, zone_sens=0):
        arm_p = arm_btn & (1 - self.arm_d)
        disarm_p = disarm_btn & (1 - self.disarm_d)
        self.arm_d = arm_btn
        self.disarm_d = disarm_btn

        pin_ok = (pin_in == self.valid_pin)
        active_mask = 0b1011 if self.state == self.S_ARMED_HOME else 0b1111
        eff_zone = zone_sens & active_mask
        sens_door = (eff_zone >> 0) & 1
        sens_win = (eff_zone >> 1) & 1
        sens_pir = (eff_zone >> 2) & 1
        sens_tamper = (zone_sens >> 3) & 1
        arm_blocked = ((zone_sens >> 3) & 1) | ((zone_sens >> 1) & 1) | ((zone_sens >> 0) & 1)
        timer_done = (tick_en == 1) and (self.timer_val == 0)

        if self.state == self.S_DISARMED:
            self.timer_val = 0
            if arm_p:
                if pin_ok and not arm_blocked:
                    self.mode_reg = arm_mode
                    self.timer_val = self.exit_ticks
                    self.err_flag = 0
                    self.retry_left = 3
                    self.state = self.S_EXIT_DELAY
                elif pin_ok and arm_blocked:
                    self.err_flag = 1
                else:
                    self._wrong_pin()

        elif self.state == self.S_EXIT_DELAY:
            if sens_tamper:
                self.breach_log |= 0b1000
                self.state = self.S_TAMPER_LOCK
            elif panic_btn:
                self.state = self.S_FULL_SIREN
            elif disarm_p and pin_ok:
                self._disarm_ok()
            else:
                if disarm_p and not pin_ok:
                    self._wrong_pin()
                if self.state == self.S_EXIT_DELAY:
                    if timer_done:
                        self.state = self.S_ARMED_AWAY if self.mode_reg else self.S_ARMED_HOME
                    elif tick_en and self.timer_val > 0:
                        self.timer_val -= 1

        elif self.state == self.S_ARMED_HOME:
            if sens_tamper:
                self.breach_log |= 0b1000
                self.state = self.S_TAMPER_LOCK
            elif panic_btn or sens_win:
                self.breach_log |= eff_zone
                self.state = self.S_FULL_SIREN
            elif sens_door:
                self.breach_log |= 0b0001
                self.timer_val = self.entry_ticks
                self.state = self.S_ENTRY_DELAY
            elif disarm_p and pin_ok:
                self._disarm_ok()
            elif disarm_p and not pin_ok:
                self._wrong_pin()

        elif self.state == self.S_ARMED_AWAY:
            if sens_tamper:
                self.breach_log |= 0b1000
                self.state = self.S_TAMPER_LOCK
            elif panic_btn or sens_win or (sens_door and sens_pir):
                self.breach_log |= eff_zone
                self.state = self.S_FULL_SIREN
            elif sens_door:
                self.breach_log |= 0b0001
                self.timer_val = self.entry_ticks
                self.state = self.S_ENTRY_DELAY
            elif sens_pir:
                self.breach_log |= 0b0100
                self.timer_val = self.pre_ticks
                self.state = self.S_PRE_ALARM
            elif disarm_p and pin_ok:
                self._disarm_ok()
            elif disarm_p and not pin_ok:
                self._wrong_pin()

        elif self.state == self.S_ENTRY_DELAY:
            if sens_tamper:
                self.breach_log |= 0b1000
                self.state = self.S_TAMPER_LOCK
            elif panic_btn or sens_win:
                self.breach_log |= eff_zone
                self.state = self.S_FULL_SIREN
            elif disarm_p and pin_ok:
                self._disarm_ok()
            else:
                if disarm_p and not pin_ok:
                    self._wrong_pin()
                if self.state == self.S_ENTRY_DELAY:
                    if timer_done:
                        self.breach_log |= eff_zone
                        self.state = self.S_FULL_SIREN
                    elif tick_en and self.timer_val > 0:
                        self.timer_val -= 1

        elif self.state == self.S_PRE_ALARM:
            if sens_tamper:
                self.breach_log |= 0b1000
                self.state = self.S_TAMPER_LOCK
            elif panic_btn or sens_door or sens_win:
                self.breach_log |= eff_zone
                self.state = self.S_FULL_SIREN
            elif disarm_p and pin_ok:
                self._disarm_ok()
            else:
                if disarm_p and not pin_ok:
                    self._wrong_pin()
                if self.state == self.S_PRE_ALARM:
                    if timer_done:
                        if sens_pir:
                            self.breach_log |= eff_zone
                            self.state = self.S_FULL_SIREN
                        else:
                            self.state = self.S_ARMED_AWAY
                    elif tick_en and self.timer_val > 0:
                        self.timer_val -= 1

        elif self.state == self.S_FULL_SIREN:
            self.breach_log |= eff_zone
            if sens_tamper:
                self.breach_log |= 0b1000
                self.state = self.S_TAMPER_LOCK
            elif disarm_p and pin_ok:
                self._disarm_ok()
            elif disarm_p and not pin_ok:
                self._wrong_pin()

        elif self.state == self.S_TAMPER_LOCK:
            self.err_flag = 1
            self.breach_log |= zone_sens

        return self.outputs()


if __name__ == "__main__":
    m = SmartHomeGoldenModel(valid_pin=0b1010, exit_ticks=2, entry_ticks=2, pre_ticks=2)

    # 1. Gagal arm karena pintu masih terbuka
    r = m.step(pin_in=0b1010, arm_mode=0, arm_btn=1, zone_sens=0b0001)
    assert r["state"] == m.S_DISARMED and r["err_flag"] == 1
    m.step(arm_btn=0)
    print("[PASS] 1. Arm ditolak saat pintu terbuka")

    # 2. Arm mode HOME -> PIR diabaikan (zone_sens = 0100)
    m.step(pin_in=0b1010, arm_mode=0, arm_btn=1, zone_sens=0b0000)
    m.step(arm_btn=0)
    for _ in range(3):
        r = m.step(tick_en=1)
    assert r["state"] == m.S_ARMED_HOME and r["door_lock"] == 1
    r = m.step(zone_sens=0b0100)
    assert r["state"] == m.S_ARMED_HOME
    print("[PASS] 2. Mode ARMED_HOME mengabaikan sensor PIR")

    # 3. Disarm lalu Arm mode AWAY
    m.step(pin_in=0b1010, disarm_btn=1)
    m.step(disarm_btn=0)
    m.step(pin_in=0b1010, arm_mode=1, arm_btn=1)
    m.step(arm_btn=0)
    for _ in range(3):
        r = m.step(tick_en=1)
    assert r["state"] == m.S_ARMED_AWAY
    print("[PASS] 3. Masuk ke mode ARMED_AWAY")

    # 4. Anti-False-Alarm: PIR sesaat -> PRE_ALARM -> pulih ke ARMED_AWAY
    r = m.step(zone_sens=0b0100)
    assert r["state"] == m.S_PRE_ALARM and r["warn_led"] == 1
    for _ in range(3):
        r = m.step(tick_en=1, zone_sens=0b0000)
    assert r["state"] == m.S_ARMED_AWAY and r["siren_en"] == 0
    print("[PASS] 4. PRE_ALARM pulih ke ARMED_AWAY (anti-false-alarm)")

    # 5. Pintu dibuka -> ENTRY_DELAY -> salah PIN 1x -> timeout -> FULL_SIREN
    r = m.step(zone_sens=0b0001)
    assert r["state"] == m.S_ENTRY_DELAY
    r = m.step(pin_in=0b0000, disarm_btn=1, zone_sens=0b0001)
    assert r["err_flag"] == 1 and r["retry_left"] == 2
    r = m.step(disarm_btn=0, zone_sens=0b0001)
    r = m.step(tick_en=1, zone_sens=0b0001)
    assert r["state"] == m.S_FULL_SIREN and r["siren_en"] == 1
    assert r["breach_log"] == 0b0101
    print("[PASS] 5. ENTRY_DELAY timeout -> FULL_SIREN & breach_log=0101")

    # 6. Disarm dari FULL_SIREN
    r = m.step(pin_in=0b1010, disarm_btn=1)
    assert r["state"] == m.S_DISARMED and r["siren_en"] == 0 and r["breach_log"] == 0
    m.step(disarm_btn=0)
    print("[PASS] 6. Disarm sukses mereset sirine dan breach_log")

    # 7. Salah PIN 3x -> S_TAMPER_LOCK
    for _ in range(3):
        r = m.step(pin_in=0b0001, arm_btn=1)
        m.step(arm_btn=0)
    assert r["state"] == m.S_TAMPER_LOCK and r["retry_left"] == 0 and r["siren_en"] == 1
    print("[PASS] 7. Salah PIN 3x -> terkunci di S_TAMPER_LOCK")
    print("SEMUA 7 SKENARIO GOLDEN MODEL SMART HOME LULUS 100%!")
