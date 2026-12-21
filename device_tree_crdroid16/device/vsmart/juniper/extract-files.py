#!/usr/bin/env -S PYTHONPATH=../../../tools/extract-utils python3
#
# crDroid 16 / LineageOS 23.2 device tree: device/vsmart/juniper/extract-files.py
# (validated by R3-96 against tools/extract-utils @ 44e3b073)
#
from extract_utils.fixups_blob import blob_fixups_user_type
from extract_utils.fixups_lib import lib_fixups, lib_fixups_user_type
from extract_utils.main import ExtractUtils, ExtractUtilsModule

namespace_imports = ['device/vsmart/juniper', 'vendor/vsmart/juniper']
lib_fixups: lib_fixups_user_type = {**lib_fixups}
blob_fixups: blob_fixups_user_type = {}

module = ExtractUtilsModule(
    'juniper',
    'vsmart',
    blob_fixups=blob_fixups,
    lib_fixups=lib_fixups,
    namespace_imports=namespace_imports,
)

if __name__ == '__main__':
    utils = ExtractUtils.device(module)
    utils.run()
