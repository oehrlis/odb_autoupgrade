# ------------------------------------------------------------------------------
# Profile...: broken-mrp-arm (test fixture, deliberately broken)
# Purpose...: Passes the local AU_PATCH check but AutoUpgrade refuses it: MRP is
#             Linux x86-64 only ("MRP patches are not available on this
#             platform", AutoUpgrade 26.7). Used by make validate-cfg tests.
# ------------------------------------------------------------------------------
AU_PROFILE_DESC="Broken on purpose: MRP on ARM.X64"
AU_PATCH=RU:19.33,OPATCH,MRP
AU_TARGET_VERSION=19
AU_PLATFORM=ARM.X64
AU_GOLD_IMAGE=NO
