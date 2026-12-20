#!/bin/bash
# smart_drive_info.sh -- show a USB drive's SMART health and run its self-tests.
#
# Part of MiSTer Linux Modernization.
# https://github.com/mcfbytes/Buildroot_MiSTer
#
# This program is free software: you can redistribute it and/or modify it under
# the terms of the GNU General Public License as published by the Free Software
# Foundation, either version 3 of the License, or (at your option) any later
# version. Distributed WITHOUT ANY WARRANTY; see <https://www.gnu.org/licenses/>.
#
# A launcher, like check_storage.sh: the tool and smartctl live in the rootfs
# (ADR 0026, docs/smart-drive-info.md).

set -uo pipefail

TOOL="/usr/sbin/mister-smart-info"

if [ ! -x "$TOOL" ]; then
	cat >&2 <<EOF

  This script needs the MiSTer Linux Modernization image.

  $TOOL is not present, which means this MiSTer is
  running an older MiSTer Linux Modernization image, or a different one
  (most likely the official one). The tool and smartctl ship inside the
  image: run Scripts > update_linux_modernization.sh to get them.

  See https://github.com/mcfbytes/Buildroot_MiSTer

EOF
	exit 1
fi

exec "$TOOL" "$@"
