# Security policy

## Supported versions

Only the newest DE10-Nano [release](https://github.com/mcfbytes/Buildroot_MiSTer/releases) (betas included)
and the newest DE25-Nano test card are supported. Please check the problem is still there on the newest one.

## Report a vulnerability

Do not open a public issue, discussion or pull request. Open the repository's **Security** tab and click
**Report a vulnerability**. The report is private.

Please include:

- the board and the release or card version;
- how the card was set up: new SD card or update, and any changed security settings;
- steps to reproduce, and what an attacker gains;
- logs or a proof of concept, if you have them, with passwords and keys removed.

## What to expect

One volunteer maintains this project. There are no promised response or fix times, and no bug bounty.
Please allow time for a fix before you publish details.

## Other projects

Report problems in MiSTer cores or the MiSTer main program to [MiSTer-devel](https://github.com/MiSTer-devel).
Report problems in Buildroot, the Linux kernel or other packaged software to those projects. If you are not
sure, or this image's settings or patches cause the problem, report it here.

## Known and intended: open logins

Stock MiSTer accepts `root` with a well-known password over the network. So do DE10-Nano cards updated from
stock or from an earlier release, and DE25-Nano test cards. Do not put these on a network you do not trust.
A new DE10-Nano SD card from this project starts hardened, but its serial console still uses that password.
This needs no report. See [remote login](../docs/user/faq.md#remote-login) and the
[security hardening plan](../docs/security-hardening-plan.md).
