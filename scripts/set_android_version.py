"""Set version and launcher-label attributes on an Android binary XML manifest."""

import argparse
from pathlib import Path
import re
import struct


def u16(data, offset):
    return struct.unpack_from("<H", data, offset)[0]


def u32(data, offset):
    return struct.unpack_from("<I", data, offset)[0]


def set_u32(data, offset, value):
    struct.pack_into("<I", data, offset, value)


def chunks(data):
    offset = u16(data, 2)
    while offset < len(data):
        kind, header, size = struct.unpack_from("<HHI", data, offset)
        if not 8 <= header <= size <= len(data) - offset:
            raise ValueError("Invalid Android XML chunk")
        yield kind, header, offset, size
        offset += size


def add_text(pool, value):
    header = u16(pool, 2)
    count, _, flags, strings, styles = struct.unpack_from("<5I", pool, 8)
    if value.isascii() and 0 < len(value) < 128:
        encoded = value.encode("ascii")
        if flags & 0x100:
            entry = bytes([len(encoded), len(encoded)]) + encoded + b"\0"
        else:
            entry = struct.pack("<H", len(encoded)) + value.encode("utf-16le") + b"\0\0"
    else:
        raise ValueError("Manifest text must be short ASCII")

    offset_table_end = header + 4 * count
    data_end = styles or len(pool)
    if not offset_table_end <= strings <= data_end <= len(pool):
        raise ValueError("Invalid Android XML string pool")
    start_of_entry = data_end - strings
    padded_entry = entry + b"\0" * (-len(entry) % 4)
    updated = bytearray(pool[:offset_table_end])
    updated.extend(struct.pack("<I", start_of_entry))
    updated.extend(pool[offset_table_end:data_end])
    updated.extend(padded_entry)
    updated.extend(pool[data_end:])
    set_u32(updated, 4, len(updated))
    set_u32(updated, 8, count + 1)
    set_u32(updated, 16, flags & ~1)
    set_u32(updated, 20, strings + 4)
    if styles:
        set_u32(updated, 24, styles + 4 + len(padded_entry))
    return updated, count


def element_attributes(manifest, offset, resource_map):
    map_start, map_count = resource_map
    first_attr, attr_size, attr_count = struct.unpack_from("<3H", manifest, offset + 8)
    if attr_count == 0:
        return {}
    if attr_size < 20:
        raise ValueError("Invalid Android manifest attribute size")
    attrs = {}
    for index in range(attr_count):
        attr = offset + first_attr + index * attr_size
        name = u32(manifest, attr + 4)
        if name < map_count:
            attrs[u32(manifest, map_start + 4 * name)] = attr
    return attrs


def patch_manifest(original, version, build, label=None):
    if u16(original, 0) != 3 or u32(original, 4) != len(original):
        raise ValueError("Expected a binary Android manifest")
    manifest = bytearray(original)
    pool = resource_map = root = None
    for kind, header, offset, size in chunks(manifest):
        if kind == 1:
            pool = offset, size
        elif kind == 0x180:
            resource_map = offset + header, (size - header) // 4
        elif kind == 0x102:
            root = offset + header
            break
    if pool is None or resource_map is None or root is None:
        raise ValueError("Android manifest is missing version metadata")
    pool_start, pool_size = pool
    attrs = element_attributes(manifest, root, resource_map)
    try:
        code_attr = attrs[0x0101021B]
        name_attr = attrs[0x0101021C]
    except KeyError as exc:
        raise ValueError("The base APK must declare versionName and versionCode") from exc
    if manifest[code_attr + 15] not in (0x10, 0x11) or build <= u32(manifest, code_attr + 16):
        raise ValueError("Choose an Android build number above the base versionCode")
    if manifest[name_attr + 15] != 3:
        raise ValueError("The base APK versionName must be a literal string")
    new_pool, version_index = add_text(manifest[pool_start:pool_start + pool_size], version)
    if label is not None:
        label_attrs = []
        for kind, header, offset, _ in chunks(manifest):
            if kind == 0x102:
                attr = element_attributes(manifest, offset + header, resource_map).get(0x01010001)
                if attr is not None:
                    label_attrs.append(attr)
        if not label_attrs:
            raise ValueError("The base APK is missing an application label")
        original_label = manifest[label_attrs[0] + 15], u32(manifest, label_attrs[0] + 16)
        new_pool, label_index = add_text(new_pool, label)
        # The base application and its launcher activity use the same original label.
        for attr in label_attrs:
            if (manifest[attr + 15], u32(manifest, attr + 16)) == original_label:
                manifest[attr + 15] = 3
                set_u32(manifest, attr + 8, label_index)
                set_u32(manifest, attr + 16, label_index)
    set_u32(manifest, code_attr + 8, 0xFFFFFFFF)
    set_u32(manifest, code_attr + 16, build)
    set_u32(manifest, name_attr + 8, version_index)
    set_u32(manifest, name_attr + 16, version_index)
    manifest[pool_start:pool_start + pool_size] = new_pool
    set_u32(manifest, 4, len(manifest))
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("version")
    parser.add_argument("--build", type=int)
    parser.add_argument("--label", help="Replace the shared application and launcher-activity label")
    args = parser.parse_args()
    match = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)(?:-[a-zA-Z0-9.-]+)?", args.version)
    if not match:
        parser.error("version must use major.minor.patch")
    major, minor, patch = map(int, match.groups())
    if minor >= 100 or patch >= 100:
        parser.error("minor and patch versions must be below 100")
    build = args.build if args.build is not None else major * 1_000_000 + minor * 10_000 + patch * 100
    if not 1 <= build <= 2_100_000_000:
        parser.error("Android build number is out of range")
    args.manifest.write_bytes(patch_manifest(args.manifest.read_bytes(), args.version, build, args.label))


if __name__ == "__main__":
    main()
