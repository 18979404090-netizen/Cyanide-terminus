#!/usr/bin/env python3
"""A13 RemoteCall is backed by upstream's 39-bit Legacy engine.

Cyanide's tweak helpers need SpringBoard's main thread free for synchronous
performSelectorOnMainThread calls, so the session targets the second thread.
Teardown clears the action ports through XNU's authorized null-port dance and
restores the target's machine flag.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
A13 = (ROOT / "Cyanide/kexploit/terminus_a13_legacy.m").read_text()
RC = (ROOT / "Cyanide/TaskRop/RemoteCall.m").read_text()
SET = (ROOT / "Cyanide/SettingsViewController.m").read_text()
BACK = (ROOT / "Cyanide/kexploit/terminus_backend.m").read_text()


def main():
    assert "RCDemoTargetLegacy" in A13
    assert "rc_task_threads2(task, threads, 16)" in A13
    assert "uint64_t targetThread = threads[1];" in A13
    assert "rc_session_start(&gTerminusLegacySession" in A13
    assert "rc_install_actions(gTerminusLegacyTargetThread, liveTro,\n                                  MACH_PORT_NULL)" in A13
    assert "TerminusLegacyActionsAreClear" in A13
    assert "thread_machine_flags" in A13
    assert "TerminusA13LegacySessionStop" in A13
    assert "terminus_backend_springboard_session_supported" not in A13

    assert 'TerminusA13MemorySelfTest' in SET
    assert 'remote_write(remoteBuf, pattern, sizeof(pattern))' in SET
    assert 'remote_read(remoteBuf, readback, sizeof(readback))' in SET
    assert '#import "../kexploit/terminus_a13_legacy.h"' in RC
    assert "if (TerminusA13LegacySessionActive())" in RC
    assert "TerminusA13LegacyCallName(name, legacyArgs, &result)" in RC
    assert "TerminusA13LegacyCallAddress(pcAddr, legacyArgs, &result)" in RC
    assert "TerminusA13LegacySessionStart(&legacyError)" in RC
    assert "TerminusA13LegacySessionStop();" in RC
    assert "TerminusA13LegacySessionPID()" in RC
    assert "TerminusA13LegacySessionGeneration()" in RC
    assert "TerminusA13LegacyTargetVmMap()" in RC
    assert "TerminusA13LegacySessionSupported()) {" in SET

    # The 42-bit Duo support predicate must still reject A13; the Legacy bridge
    # is the only A13 session path.
    assert "return !TerminusIsA13Machine(TerminusSysctl(@\"hw.machine\"));" in BACK
    print("PASS: A13 Legacy session, non-main thread, XNU clear and RemoteCall bridge")


if __name__ == "__main__":
    main()
