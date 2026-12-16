# Device-ID inventory

Generated 2026-12-16 18:34 UTC. VID:PID → commits and dispositions (how each device's support is covered in the 6.18 build).

| Device | Commits (disposition) |
|---|---|
| `0411:0242` | `2371fb1aa` (dropped-obsolete) |
| `0411:029b` | `2371fb1aa` (dropped-obsolete) |
| `0411:03d1` | `143ce187e` (dropped-deliberate) |
| `044f:*` | `5a7965488` (dropped-deliberate) |
| `045e:*` | `5a7965488` (dropped-deliberate) |
| `045e:02d1` | `a2242dd85` (carried) |
| `045e:02dd` | `a2242dd85` (carried), `c708f2222` (dropped-deliberate) |
| `045e:02e3` | `a2242dd85` (carried), `af27afc4c` (dropped-upstream), `8270e78f4` (dropped-deliberate) |
| `045e:02e6` | `817ace70b` (carried), `4ddd8ec3d` (dropped-deliberate), `c708f2222` (dropped-deliberate), `d5beb5aa6` (dropped-deliberate), `d776ddb4e` (dropped-deliberate) |
| `045e:02ea` | `a2242dd85` (carried) |
| `045e:02fe` | `817ace70b` (carried), `4ddd8ec3d` (dropped-deliberate), `c708f2222` (dropped-deliberate), `d5beb5aa6` (dropped-deliberate), `d776ddb4e` (dropped-deliberate) |
| `045e:0b00` | `a2242dd85` (carried), `af27afc4c` (dropped-upstream), `409f81077` (dropped-deliberate), `8270e78f4` (dropped-deliberate), `e2eb39e6f` (dropped-deliberate) |
| `045e:0b0a` | `af27afc4c` (dropped-upstream) |
| `045e:0b12` | `a2242dd85` (carried), `af27afc4c` (dropped-upstream) |
| `045e:0b13` | `9a8cb6a93` (dropped-upstream) |
| `045e:0b22` | `c784a6856` (carried), `adbaaea91` (dropped-upstream) |
| `046d:4024` | `fc8f3c2c6` (carried) |
| `046d:404d` | `b745ce6d9` (carried), `fc8f3c2c6` (carried) |
| `046d:c24f` | `8a100f2ed` (dropped-deliberate) |
| `046d:c266` | `43c52e9ef` (dropped-deliberate) |
| `046d:c267` | `43c52e9ef` (dropped-deliberate) |
| `046d:c293` | `8a100f2ed` (dropped-deliberate) |
| `046d:c294` | `8a100f2ed` (dropped-deliberate) |
| `046d:c295` | `8a100f2ed` (dropped-deliberate) |
| `046d:c298` | `8a100f2ed` (dropped-deliberate) |
| `046d:c299` | `8a100f2ed` (dropped-deliberate) |
| `046d:c29a` | `8a100f2ed` (dropped-deliberate) |
| `046d:c29b` | `8a100f2ed` (dropped-deliberate) |
| `046d:c29c` | `8a100f2ed` (dropped-deliberate) |
| `046d:ca03` | `8a100f2ed` (dropped-deliberate) |
| `04bb:0953` | `2371fb1aa` (dropped-obsolete) |
| `04ca:8602` | `143ce187e` (dropped-deliberate) |
| `054c:05c4` | `0b2ffdd1d` (carried), `52a56ae3d` (carried), `5c410e935` (carried), `1412bd707` (dropped-upstream) |
| `054c:09cc` | `0b2ffdd1d` (carried), `52a56ae3d` (carried), `5c410e935` (carried), `1412bd707` (dropped-upstream) |
| `054c:0ba0` | `52a56ae3d` (carried), `5c410e935` (carried), `1412bd707` (dropped-upstream) |
| `054c:0ce6` | `0b2ffdd1d` (carried), `52a56ae3d` (carried), `60e08955f` (carried), `b76b4bc6a` (carried), `f84543926` (carried), `0d60c3482` (dropped-upstream) |
| `054c:0df2` | `0b2ffdd1d` (carried), `60e08955f` (carried), `b76b4bc6a` (carried), `0d60c3482` (dropped-upstream) |
| `056e:4007` | `2371fb1aa` (dropped-obsolete) |
| `056e:4008` | `0d8641a2b` (dropped-deliberate) |
| `056e:400e` | `2371fb1aa` (dropped-obsolete) |
| `056e:400f` | `2371fb1aa` (dropped-obsolete) |
| `056e:4011` | `143ce187e` (dropped-deliberate) |
| `057e:0306` | `0d7778d1f` (carried), `15968bc26` (carried), `47dc53a22` (carried) |
| `057e:0330` | `0d7778d1f` (carried), `15968bc26` (carried), `47dc53a22` (carried) |
| `057e:0337` | `77862a67f` (carried) |
| `057e:2006` | `45283785a` (carried), `9bdab534b` (dropped-upstream), `c4ec5cb40` (dropped-upstream) |
| `057e:2007` | `45283785a` (carried), `484f68172` (carried), `60821059c` (carried), `9bdab534b` (dropped-upstream), `c4ec5cb40` (dropped-upstream) |
| `057e:2007 (nesl/nesr — not a distinct pid; shared with the ordinary joy-con r id-table entry, disambiguated purely by an internal ctlr_type handshake byte read at runtime, report->subcmd_reply.data[2] == 0x09/0x0a; no new hid_device_id entry is added for nes at all, in either the fork or vanilla)` | `e155f6a2f` (dropped-upstream) |
| `057e:2009` | `60821059c` (carried), `66ba034e3` (carried), `a14b5e8e1` (carried), `9bdab534b` (dropped-upstream), `c4ec5cb40` (dropped-upstream), `f9c64d8cd` (dropped-upstream) |
| `057e:200a` | `f9c64d8cd` (dropped-upstream) |
| `057e:200e` | `60821059c` (carried), `9bdab534b` (dropped-upstream), `c4ec5cb40` (dropped-upstream), `f9c64d8cd` (dropped-upstream) |
| `057e:2017` | `c4ec5cb40` (dropped-upstream) |
| `057e:2017 (snescon — dedicated pid, own hid_usb_device + hid_bluetooth_device id-table entries)` | `e155f6a2f` (dropped-upstream) |
| `057e:2019` | `d3aa7de23` (carried), `2799f8b94` (dropped-upstream), `c4ec5cb40` (dropped-upstream) |
| `057e:201e` | `b00a72159` (carried), `d3aa7de23` (carried), `c4ec5cb40` (dropped-upstream) |
| `0738:*` | `5a7965488` (dropped-deliberate) |
| `07b5:0312` | `4b7c297c2` (dropped-deliberate) |
| `07b8:8179` | `0d8641a2b` (dropped-deliberate) |
| `0810:0001` | `0d7b4fc7e` (dropped-deliberate) |
| `0810:0002` | `0d7b4fc7e` (dropped-deliberate) |
| `0846:9052` | `2371fb1aa` (dropped-obsolete) |
| `0846:9055` | `143ce187e` (dropped-deliberate) |
| `0925:0005` | `9f59d13d5` (dropped-deliberate) |
| `0a12:0001` | `b02a4a011` (carried) |
| `0b05:17d3` | `7436e2d6e` (dropped-deliberate) |
| `0b05:1841` | `143ce187e` (dropped-deliberate) |
| `0b05:184c` | `143ce187e` (dropped-deliberate) |
| `0b05:1870` | `143ce187e` (dropped-deliberate) |
| `0b05:1874` | `143ce187e` (dropped-deliberate) |
| `0b05:19aa` | `143ce187e` (dropped-deliberate) |
| `0b9a:016a` | `2917c67b8` (carried), `e503d193c` (carried) |
| `0b9a:0800` | `8179ac736` (carried), `9b9aebfac` (carried) |
| `0bda:0179` | `0d8641a2b` (dropped-deliberate), `33ff5146a` (dropped-deliberate), `3740d5b88` (dropped-deliberate), `bdedb82d2` (dropped-deliberate), `109599db7` (dropped-obsolete) |
| `0bda:0811` | `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate), `2371fb1aa` (dropped-obsolete) |
| `0bda:0820` | `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate), `2371fb1aa` (dropped-obsolete) |
| `0bda:0821` | `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate), `2371fb1aa` (dropped-obsolete) |
| `0bda:0823` | `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate), `2371fb1aa` (dropped-obsolete) |
| `0bda:1a2b` | `e2c082ef9` (dropped-upstream) |
| `0bda:2006` | `794e6f002` (dropped-upstream) |
| `0bda:2102` | `143ce187e` (dropped-deliberate) |
| `0bda:8179` | `0d8641a2b` (dropped-deliberate), `33ff5146a` (dropped-deliberate), `3740d5b88` (dropped-deliberate), `bdedb82d2` (dropped-deliberate), `109599db7` (dropped-obsolete) |
| `0bda:8731` | `794e6f002` (dropped-upstream), `3740d5b88` (dropped-deliberate) |
| `0bda:8811` | `794e6f002` (dropped-upstream), `33ff5146a` (dropped-deliberate), `3740d5b88` (dropped-deliberate) |
| `0bda:8812` | `33ff5146a` (dropped-deliberate), `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate) |
| `0bda:881a` | `33ff5146a` (dropped-deliberate), `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate) |
| `0bda:881b` | `33ff5146a` (dropped-deliberate), `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate) |
| `0bda:881c` | `33ff5146a` (dropped-deliberate), `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate) |
| `0bda:8822` | `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate), `2371fb1aa` (dropped-obsolete) |
| `0bda:a811` | `3740d5b88` (dropped-deliberate), `2371fb1aa` (dropped-obsolete) |
| `0bda:b812` | `143ce187e` (dropped-deliberate), `33ff5146a` (dropped-deliberate), `c70a3fc27` (dropped-deliberate) |
| `0bda:b81a` | `143ce187e` (dropped-deliberate) |
| `0bda:b820` | `794e6f002` (dropped-upstream), `3740d5b88` (dropped-deliberate) |
| `0bda:b82b` | `794e6f002` (dropped-upstream), `3740d5b88` (dropped-deliberate) |
| `0bda:b82c` | `143ce187e` (dropped-deliberate), `33ff5146a` (dropped-deliberate), `c70a3fc27` (dropped-deliberate) |
| `0bda:c80c` | `794e6f002` (dropped-upstream), `3740d5b88` (dropped-deliberate) |
| `0bda:c811` | `8ad2b5ad6` (carried), `794e6f002` (dropped-upstream), `33ff5146a` (dropped-deliberate), `3740d5b88` (dropped-deliberate), `c70a3fc27` (dropped-deliberate) |
| `0bda:c820` | `794e6f002` (dropped-upstream), `3740d5b88` (dropped-deliberate) |
| `0bda:c821` | `794e6f002` (dropped-upstream), `3740d5b88` (dropped-deliberate) |
| `0bda:c82a` | `794e6f002` (dropped-upstream), `3740d5b88` (dropped-deliberate) |
| `0bda:c82b` | `794e6f002` (dropped-upstream), `3740d5b88` (dropped-deliberate) |
| `0bda:f179` | `0d8641a2b` (dropped-deliberate), `33ff5146a` (dropped-deliberate), `3740d5b88` (dropped-deliberate), `bdedb82d2` (dropped-deliberate) |
| `0df6:0076` | `0d8641a2b` (dropped-deliberate) |
| `0e66:0023` | `2371fb1aa` (dropped-obsolete) |
| `0e66:0025` | `143ce187e` (dropped-deliberate) |
| `0e6f:*` | `5a7965488` (dropped-deliberate) |
| `0e8d:760a` | `7436e2d6e` (dropped-deliberate) |
| `0e8d:760b` | `7436e2d6e` (dropped-deliberate) |
| `0e8f:0003` | `0d7b4fc7e` (dropped-deliberate) |
| `0eb7:0001` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0eb7:0004` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0eb7:0005` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0eb7:0006` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0eb7:0007` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0eb7:0011` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0eb7:0020` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0eb7:0e03` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0eb7:183b` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0eb7:6204` | `8908e0fe1` (carried), `e82a59280` (carried), `ed8f8e6ce` (carried) |
| `0f0d:*` | `5a7965488` (dropped-deliberate) |
| `0f30:0111` | `0d7b4fc7e` (dropped-deliberate) |
| `0x04ca:0x3802 (mt7921)` | `40120d090` (dropped-upstream) |
| `0x0b05:0x190e (8761bu)` | `40120d090` (dropped-upstream) |
| `0x0bda:0x0811` | `993b82e31` (dropped-deliberate) |
| `0x0bda:0x0821` | `993b82e31` (dropped-deliberate) |
| `0x0bda:0x0823` | `993b82e31` (dropped-deliberate) |
| `0x0bda:0x8812` | `993b82e31` (dropped-deliberate) |
| `0x0bda:0x881a` | `993b82e31` (dropped-deliberate) |
| `0x0bda:0x881b` | `993b82e31` (dropped-deliberate) |
| `0x0bda:0x881c` | `993b82e31` (dropped-deliberate) |
| `0x0bda:0xb812` | `993b82e31` (dropped-deliberate) |
| `0x0bda:0xb81a` | `993b82e31` (dropped-deliberate) |
| `0x0bda:0xb82c` | `993b82e31` (dropped-deliberate) |
| `0x410c (bcm43430b0)` | `40120d090` (dropped-upstream) |
| `0x51` | `1337de1fd` (carried) |
| `0x68` | `1337de1fd` (carried), `e40563ae1` (carried) |
| `0x6f` | `1337de1fd` (carried) |
| `0x7392:0xc811` | `fc09a292a` (dropped-deliberate) |
| `0x7392:0xd811` | `fc09a292a` (dropped-deliberate) |
| `1038:1410` | `4b7c297c2` (dropped-deliberate) |
| `10f5:*` | `5a7965488` (dropped-deliberate) |
| `11c0:5506` | `4b7c297c2` (dropped-deliberate) |
| `11c2:2208` | `4b7c297c2` (dropped-deliberate) |
| `1209:595a` | `41c45f378` (carried) |
| `1209:faca` | `5bdbf2f7e` (carried) |
| `13b1:0043` | `143ce187e` (dropped-deliberate) |
| `13b1:0045` | `143ce187e` (dropped-deliberate) |
| `13d3:3431` | `7436e2d6e` (dropped-deliberate) |
| `13d3:3434` | `7436e2d6e` (dropped-deliberate) |
| `146b:0902` | `4b7c297c2` (dropped-deliberate) |
| `148f:7601` | `7436e2d6e` (dropped-deliberate) |
| `148f:760a` | `7436e2d6e` (dropped-deliberate) |
| `148f:760b` | `7436e2d6e` (dropped-deliberate) |
| `148f:760c` | `7436e2d6e` (dropped-deliberate) |
| `148f:760d` | `7436e2d6e` (dropped-deliberate) |
| `1532:*` | `5a7965488` (dropped-deliberate) |
| `16c0:05e1` | `a6165424f` (dropped-upstream), `ec75e65f8` (dropped-upstream) |
| `16d0:1460` | `41c45f378` (carried) |
| `18d1:9400` | `9521b003c` (dropped-upstream) |
| `18d8:0002` | `70e391b81` (carried) |
| `2001:330f` | `0d8641a2b` (dropped-deliberate) |
| `2001:3310` | `0d8641a2b` (dropped-deliberate) |
| `2001:3311` | `0d8641a2b` (dropped-deliberate) |
| `2001:3314` | `2371fb1aa` (dropped-obsolete) |
| `2001:3318` | `2371fb1aa` (dropped-obsolete) |
| `2001:331b` | `0d8641a2b` (dropped-deliberate) |
| `2001:331c` | `143ce187e` (dropped-deliberate) |
| `2001:331d` | `794e6f002` (dropped-upstream) |
| `2001:331e` | `143ce187e` (dropped-deliberate) |
| `2001:331f` | `143ce187e` (dropped-deliberate) |
| `2001:3322` | `143ce187e` (dropped-deliberate) |
| `2001:3d04` | `7436e2d6e` (dropped-deliberate) |
| `2019:ab32` | `2371fb1aa` (dropped-obsolete) |
| `20bc:5500` | `4b7c297c2` (dropped-deliberate) |
| `20d6:*` | `5a7965488` (dropped-deliberate) |
| `20f4:804b` | `2371fb1aa` (dropped-obsolete) |
| `20f4:805a` | `143ce187e` (dropped-deliberate) |
| `20f4:808a` | `143ce187e` (dropped-deliberate) |
| `2341:8037` | `70e391b81` (carried) |
| `2357:010c` | `0d8641a2b` (dropped-deliberate) |
| `2357:0115` | `143ce187e` (dropped-deliberate) |
| `2357:0116` | `143ce187e` (dropped-deliberate) |
| `2357:0117` | `143ce187e` (dropped-deliberate) |
| `2357:011e` | `33a0521fd` (dropped-deliberate), `2371fb1aa` (dropped-obsolete) |
| `2357:011f` | `33a0521fd` (dropped-deliberate), `2371fb1aa` (dropped-obsolete) |
| `2357:0120` | `33a0521fd` (dropped-deliberate), `2371fb1aa` (dropped-obsolete) |
| `2357:012d` | `143ce187e` (dropped-deliberate) |
| `2357:012e` | `143ce187e` (dropped-deliberate) |
| `2357:0138` | `143ce187e` (dropped-deliberate) |
| `2357:014b` | `c129b0fac` (carried-as-package) |
| `2357:014e` | `c129b0fac` (carried-as-package) |
| `2357:0604` | `3fb48dc16` (dropped-upstream) |
| `24c6:*` | `5a7965488` (dropped-deliberate) |
| `2604:0013` | `c129b0fac` (carried-as-package) |
| `2604:0014` | `c129b0fac` (carried-as-package) |
| `2604:001f` | `c129b0fac` (carried-as-package) |
| `2604:0020` | `c129b0fac` (carried-as-package) |
| `2717:4106` | `7436e2d6e` (dropped-deliberate) |
| `2955:0001` | `7436e2d6e` (dropped-deliberate) |
| `2955:1001` | `7436e2d6e` (dropped-deliberate) |
| `2955:1003` | `7436e2d6e` (dropped-deliberate) |
| `2a5f:1000` | `7436e2d6e` (dropped-deliberate) |
| `2c22:2303` | `f3c75eb02` (carried) |
| `2c4e:0105` | `794e6f002` (dropped-upstream) |
| `2c4e:0107` | `143ce187e` (dropped-deliberate) |
| `2c4e:010a` | `143ce187e` (dropped-deliberate) |
| `2c4e:0115` | `6332499e7` (dropped-upstream) |
| `2dc8:3106` | `7c75b1b46` (carried), `6eec2a515` (dropped-upstream) |
| `2e24:*` | `5a7965488` (dropped-deliberate) |
| `303a:83f7` | `7b4cc76d6` (carried) |
| `3625:0110` | `c129b0fac` (carried-as-package) |
| `368b:8870` | `c129b0fac` (carried-as-package) |
| `368b:8871` | `c129b0fac` (carried-as-package) |
| `368b:88df` | `c129b0fac` (carried-as-package) |
| `368b:88e0` | `c129b0fac` (carried-as-package) |
| `368b:88e1` | `c129b0fac` (carried-as-package) |
| `368b:88e2` | `c129b0fac` (carried-as-package) |
| `368b:88e3` | `c129b0fac` (carried-as-package) |
| `368b:88e5` | `c129b0fac` (carried-as-package) |
| `368b:8d45` | `c129b0fac` (carried-as-package) |
| `368b:8d46` | `c129b0fac` (carried-as-package) |
| `368b:8d47` | `c129b0fac` (carried-as-package) |
| `368b:8d48` | `c129b0fac` (carried-as-package) |
| `368b:8d49` | `c129b0fac` (carried-as-package) |
| `368b:8d4a` | `c129b0fac` (carried-as-package) |
| `368b:8d81` | `c129b0fac` (carried-as-package) |
| `368b:8d83` | `c129b0fac` (carried-as-package) |
| `368b:8d84` | `c129b0fac` (carried-as-package) |
| `368b:8d85` | `c129b0fac` (carried-as-package) |
| `368b:8d86` | `c129b0fac` (carried-as-package) |
| `368b:8d88` | `c129b0fac` (carried-as-package) |
| `368b:8d89` | `c129b0fac` (carried-as-package) |
| `368b:8d8a` | `c129b0fac` (carried-as-package) |
| `368b:8d8b` | `c129b0fac` (carried-as-package) |
| `368b:8d8c` | `c129b0fac` (carried-as-package) |
| `368b:8d8d` | `c129b0fac` (carried-as-package) |
| `368b:8d90` | `c129b0fac` (carried-as-package) |
| `368b:8d91` | `c129b0fac` (carried-as-package) |
| `368b:8d92` | `c129b0fac` (carried-as-package) |
| `368b:8d99` | `c129b0fac` (carried-as-package) |
| `37d7:2401` | `c035c21c0` (carried) |
| `37d7:xxxx (vader 3/4 detected by usb product string)` | `c035c21c0` (carried) |
| `3823:6249` | `2371fb1aa` (dropped-obsolete) |
| `7392:7710` | `7436e2d6e` (dropped-deliberate) |
| `7392:a811` | `2371fb1aa` (dropped-obsolete) |
| `7392:a812` | `2371fb1aa` (dropped-obsolete) |
| `7392:a813` | `2371fb1aa` (dropped-obsolete) |
| `7392:b611` | `2371fb1aa` (dropped-obsolete) |
| `7392:b811` | `0d8641a2b` (dropped-deliberate) |
| `7392:b822` | `143ce187e` (dropped-deliberate), `115b1d1ae` (dropped-obsolete) |
| `7392:c611` | `a10f4246f` (dropped-upstream) |
| `7392:c811` | `794e6f002` (dropped-upstream) |
| `7392:c822` | `143ce187e` (dropped-deliberate) |
| `7392:d811` | `794e6f002` (dropped-upstream) |
| `7392:d822` | `143ce187e` (dropped-deliberate) |
| `7392:e822` | `143ce187e` (dropped-deliberate) |
| `7392:f822` | `143ce187e` (dropped-deliberate) |
| `8380:1850` | `4b7c297c2` (dropped-deliberate) |
| `a69c:8800` | `c129b0fac` (carried-as-package) |
| `a69c:8801` | `c129b0fac` (carried-as-package) |
| `a69c:88dc` | `c129b0fac` (carried-as-package) |
| `a69c:88dd` | `c129b0fac` (carried-as-package) |
| `a69c:88de` | `c129b0fac` (carried-as-package) |
| `a69c:8d40` | `c129b0fac` (carried-as-package) |
| `a69c:8d41` | `c129b0fac` (carried-as-package) |
| `a69c:8d80` | `c129b0fac` (carried-as-package) |
| `a69c:8d81` | `c129b0fac` (carried-as-package) |
| `a69c:8d83` | `c129b0fac` (carried-as-package) |
| `d7d7:0041` | `b1b168eb6` (carried), `97a398176` (dropped-deliberate) |
| `nxp:pcf8563` | `6827e7644` (carried) |
| `portb:11` | `246984fce` (carried) |
| `portb:24` | `246984fce` (carried) |
