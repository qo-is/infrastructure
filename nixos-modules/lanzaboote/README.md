# Secure Boot and TPM2 Disk Unlock

`qois.lanzaboote.enable` replaces the boot loader with [Lanzaboote](https://github.com/nix-community/lanzaboote)
(signed systemd-boot and UKIs) and enables measured boot. Every LUKS device in `boot.initrd.luks.devices`
is bound to the TPM2 with a `systemd-pcrlock` policy over PCRs 0, 1, 2, 3, 4 and 7. When the boot chain
is intact, the host reboots without a passphrase. The passphrase keyslot is kept as the fallback,
so initrd SSH unlock still works.

The policy no longer matches after a firmware update or a changed firmware setting (PCRs 0–3),
so the next boot asks for the passphrase. Lanzaboote updates the policy for new NixOS generations
automatically.

Requirements: systemd initrd (`boot.initrd.systemd.enable`), LUKS2 volumes, a TPM2 supported by
`systemd-pcrlock` (check with `/run/current-system/systemd/lib/systemd/systemd-pcrlock is-supported`)
and at most 4 generations on the ESP.

## Enrollment on a New Host

The keys and the TPM2 policy enroll themselves, apart from one physical step:

1. Deploy. `generate-sb-keys` creates the keys in `/var/lib/sbctl`, and `prepare-sb-auto-enroll` writes
   `PK.auth`, `KEK.auth` and `db.auth` to `<efiSysMountPoint>/loader/keys/auto/`.
   `sbctl verify` should list the boot loader and UKIs as signed.
1. Make sure the firmware boots systemd-boot (`\EFI\systemd\systemd-bootx64.efi` on each ESP).
   Lanzaboote does not create UEFI boot entries, so a host migrated from GRUB still has to have them set up:
   ```bash
   efibootmgr -c -d /dev/nvme0n1 -p 1 -L "Lanzaboote primary" -l '\EFI\systemd\systemd-bootx64.efi'
   efibootmgr -o XXXX,YYYY # New entries first
   ```
1. Physically (or via KVM) enter the firmware setup, enable Secure Boot and clear the Platform Key
   to switch to Setup Mode.
1. Reboot. systemd-boot enrolls the prepared keys (`secure-boot-enroll force`). Unlock with the passphrase
   once more. `bootctl status` should now report `Secure Boot: enabled (user)`.
1. Add the first TPM2 keyslot to each LUKS device by hand. The `auto-cryptenroll*.service` units
   unlock the device through an existing TPM2 keyslot, so they cannot enroll a passphrase-only device:
   ```bash
   systemd-cryptenroll --tpm2-device=auto --tpm2-pcrlock=/var/lib/systemd/pcrlock.json <device>
   ```
   `systemd-cryptenroll <device>` should list a `password` and a `tpm2` slot.
1. Reboot. The LUKS devices unlock without a passphrase.

With several ESPs, `prepare-sb-auto-enroll` only writes the keys to the primary one
([lanzaboote#651](https://github.com/nix-community/lanzaboote/issues/651)), so boot from the primary ESP for the
key enrollment or copy `loader/keys/auto/` to the others.

## Re-Enrollment

The TPM2 policy lives in an NV index that `systemd-pcrlock` updates in place, so new generations
and enrolled keyslots keep working without re-enrollment.

After replacing or clearing the TPM, or when the policy got out of sync (e.g. the boot loader install
fails with `None of the alternative values for PCR 4 encoded in policy match the current TPM state`),
reinitialize the policy and re-enroll every device:

```bash
/run/current-system/systemd/lib/systemd/systemd-pcrlock remove-policy
rm /var/lib/systemd/pcrlock.json
/run/current-system/bin/switch-to-configuration boot # Or deploy
reboot # systemd-pcrlock-make-policy.service recreates the policy, unlock with the passphrase
systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto \
  --tpm2-pcrlock=/var/lib/systemd/pcrlock.json <device> # Prompts for the passphrase
```
