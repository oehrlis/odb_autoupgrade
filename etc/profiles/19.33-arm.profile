# ------------------------------------------------------------------------------
# OraDBA - Oracle Database Infrastructure and Security, 5630 Muri, Switzerland
# ------------------------------------------------------------------------------
# Profile...: 19.33-arm
# Purpose...: Linux aarch64 (ARM.X64): RU 19.33 with OPatch, OJVM, Data Pump
#             bundle patch and the latest CSPU at download time.
# Notes.....: No MRP - MRP is Linux x86-64 only; the monthly patch on ARM is
#             CSPU (downloaded 19.33.0.0.261117 on 2026-12-02).
#             AU_GOLD_IMAGE=NO: OUA gold images are LINUX.X64 only
#             (VDGI_LINUX_X64_REQUIRED). create_home needs the base release
#             LINUX.ARM64_1919000_db_home.zip in the download folder - see
#             doc/container-build.md. 19c on ARM: Oracle Linux 8 (the 19.19
#             installer needs libnsl.so.2, which no OL 9 aarch64 package has).
# Reference.: doc/patch-profiles.md, doc/container-build.md
# License...: Apache License Version 2.0
# ------------------------------------------------------------------------------
AU_PROFILE_DESC="ARM.X64: RU 19.33 with OPatch, OJVM, Data Pump bundle and the latest CSPU at download time"
AU_PATCH=RU:19.33,OPATCH,OJVM:19.33,DPBP,CSPU
AU_TARGET_VERSION=19
AU_PLATFORM=ARM.X64
AU_GOLD_IMAGE=NO
