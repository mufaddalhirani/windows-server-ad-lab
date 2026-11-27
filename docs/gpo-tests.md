# Group Policy Test Cases

**Status:** All tests not run — VM build pending

These are planned acceptance tests, not results. Run them only after DC01 is healthy and MEMBER01 is joined to the lab domain. Record the actual date, test account, computer, GPO version, observed output, and a sanitized screenshot or text capture. Never capture passwords or password-reset screens.

## Common preconditions

- [ ] MEMBER01 is at the expected static IP and uses DC01 for DNS.
- [ ] The computer object is in the intended member-computer OU.
- [ ] The test user is in `Lab-TestUsers` and has completed the first-logon password reset.
- [ ] Each GPO is linked at the intended OU and enabled; security filtering is documented.
- [ ] `gpupdate /force`, sign-out/sign-in, and a reboot have been attempted where required.
- [ ] A rollback exists for every restrictive policy.
- [ ] A clean snapshot was taken before policy enforcement.

Use a non-administrative test account for user-policy tests. Elevate only for read-only diagnostics such as `gpresult /r` or Resultant Set of Policy.

## GPO-LOGON-01: Logon banner

**Target:** `LAB-Logon-Banner`, linked to the member-computer OU.

**Configuration under test:** Computer Configuration > Policies > Windows Settings > Security Settings > Local Policies > Security Options:

- Interactive logon: Message text for users attempting to log on
- Interactive logon: Message title for users attempting to log on

**Steps**

1. Confirm the GPO is linked and enabled for MEMBER01.
2. Run `gpupdate /force` and restart MEMBER01.
3. Sign out. At the Windows sign-in screen, start a logon with the test account.
4. Read the title and message before entering credentials.
5. Capture the banner without capturing any credential entry.
6. Run `gpresult /r` and `rsop.msc`; confirm `LAB-Logon-Banner` is applied to the computer.

**Expected:** The configured lab-only title and message appear before authentication. The GPO appears in the computer's resultant policy.

**Rollback:** Unlink the GPO or set both values to **Not Configured**, refresh, and reboot.

**Evidence:** Banner screenshot, GPO/resultant-policy screenshot, observed result, and date.  
**Status:** Not run.

## GPO-DRIVE-01: Mapped drive

**Target:** `LAB-Mapped-Drive`, linked to the test-user OU with filtering to `Lab-TestUsers`.

**Configuration under test:** User Configuration > Preferences > Windows Settings > Drive Maps:

- Action: Create
- Drive letter: `M:`
- Location: `\\DC01\LabShare`
- No embedded credentials

**Steps**

1. Confirm the share exists on DC01 and the test user can read a harmless test file when accessing the UNC path directly.
2. Confirm the GPO link, group filtering, and absence of a conflicting existing drive map.
3. Run `gpupdate /force` as the test user, then sign out and back in. Reboot if the map is still absent.
4. Open File Explorer and confirm drive `M:` appears.
5. Create a temporary test file in the mapped drive and verify it appears in the share.
6. Sign out and back in again to confirm the mapping persists.
7. Run `gpresult /r` as the test user and confirm the mapped-drive GPO is in the applied set.

**Expected:** Drive `M:` maps to the UNC path without prompting for credentials; read/write matches the configured share and NTFS permissions; the GPO is applied to the user.

**Failure checks:** DNS resolution of DC01, share/NTFS permissions, user group membership, filtering, drive-letter conflict, and GPO status.

**Rollback:** Delete the drive-map item, set it to **Not Configured**, refresh, and remove any test files.

**Evidence:** Drive properties, successful file access, resultant-policy output, observed result, and date.  
**Status:** Not run.

## GPO-USB-01: Narrow USB/removable-storage restriction

**Target:** `LAB-USB-Restriction`, linked only to the dedicated MEMBER01 test-computer OU.

**Configuration under test:** Use a specific removable-storage device class/instance restriction under Computer Configuration > Policies > System > Device Installation > Device Installation Restrictions. Do not block the entire USB hierarchy unless blocking input devices is an intentional, separately reviewed test.

**Steps**

1. Record the exact test USB device's hardware ID/device class and confirm MEMBER01 can access it before enforcement.
2. Confirm the GPO is scoped only to the test computer and that a rollback snapshot exists.
3. Apply the GPO, run `gpupdate /force`, and restart MEMBER01.
4. Reconnect the approved test storage device.
5. Attempt to enumerate the device in Device Manager and access its volume.
6. Confirm the intended device is blocked while the lab keyboard/mouse continue to work.
7. Run `gpresult /r` and inspect the applied computer policy.
8. Review Device Manager or the relevant operational event log for the policy block reason.

**Expected:** Only the targeted removable-storage device is unavailable; essential USB input devices still work; the USB GPO appears in resultant policy.

**Rollback:** Unlink the USB GPO or set the restriction to **Not Configured**, run `gpupdate /force`, restart, and reconnect the device. Verify access is restored before removing the snapshot.

**Evidence:** Sanitized device ID/class, block observation, input-device check, resultant-policy output, rollback observation, and date.  
**Status:** Not run.

## GPO-RESULT-01: Resultant Set of Policy and conflict check

**Target:** All three lab GPOs.

**Steps**

1. Sign in as the test user on MEMBER01.
2. Run `gpresult /r` from an elevated Windows PowerShell or Command Prompt.
3. Open `rsop.msc` and compare the applied GPO list with the planned links.
4. Confirm `LAB-Logon-Banner` and `LAB-USB-Restriction` apply to the computer.
5. Confirm `LAB-Mapped-Drive` applies to the user and that `Lab-TestUsers` filtering is satisfied.
6. Check that no domain-root or unrelated GPO overrides the intended setting.
7. Record any warning or error. Do not treat a missing report as proof that policy worked.
8. Run `scripts/Verify-Domain.ps1` and review its GPO-result check separately.

**Expected:** The expected GPO names appear for the correct user/computer scope, with no unexplained policy conflict or processing error.

**Evidence:** Sanitized `gpresult /r` text, resultant-policy screenshots, verification-script output, observed result, and date.  
**Status:** Not run.

## Results log template

Duplicate this table for actual runs. Keep **Expected** and **Observed** separate.

| Test ID | Date | User/computer | Expected | Observed | PASS/FAIL/NOT RUN | Evidence reference | Follow-up |
|---|---|---|---|---|---|---|---|
| GPO-LOGON-01 |  |  | Banner and computer GPO applied |  | NOT RUN |  |  |
| GPO-DRIVE-01 |  |  | Drive M and user GPO applied |  | NOT RUN |  |  |
| GPO-USB-01 |  |  | Target storage blocked; input works |  | NOT RUN |  |  |
| GPO-RESULT-01 |  |  | Correct resultant policy set |  | NOT RUN |  |  |
