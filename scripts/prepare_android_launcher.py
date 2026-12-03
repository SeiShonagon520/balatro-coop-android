"""Render Android launcher sizes from a user-supplied original game icon."""

import argparse
from io import BytesIO
from pathlib import Path
import struct

from PIL import Image


def open_game_icon(source):
    if source.suffix.lower() != ".exe":
        return Image.open(source).convert("RGBA")

    import pefile

    with pefile.PE(str(source), fast_load=True) as executable:
        executable.parse_data_directories(
            directories=[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_RESOURCE"]]
        )
        resources = {entry.id: entry for entry in executable.DIRECTORY_ENTRY_RESOURCE.entries}

        def resource_bytes(entry):
            data = entry.directory.entries[0].data.struct
            return executable.get_data(data.OffsetToData, data.Size)

        group = resource_bytes(resources[14].directory.entries[0])
        _, kind, count = struct.unpack_from("<HHH", group)
        if kind != 1 or count == 0:
            raise ValueError("The executable does not contain a launcher icon")

        def best_size(index):
            width, height, _, _, _, depth, _, _ = struct.unpack_from(
                "<BBBBHHIH", group, 6 + index * 14
            )
            return (width or 256) * (height or 256), depth

        index = max(range(count), key=best_size)
        width, height, colors, reserved, planes, depth, _, icon_id = struct.unpack_from(
            "<BBBBHHIH", group, 6 + index * 14
        )
        icon = next(entry for entry in resources[3].directory.entries if entry.id == icon_id)
        payload = resource_bytes(icon)
        header = struct.pack("<HHHBBBBHHII", 0, 1, 1, width, height, colors, reserved,
                             planes, depth, len(payload), 22)
        return Image.open(BytesIO(header + payload)).convert("RGBA")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Original Balatro.exe, ICO or PNG")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    image = open_game_icon(args.source)
    if image.width != image.height:
        raise ValueError("The original launcher icon must be square")
    args.output.mkdir(parents=True, exist_ok=True)
    sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for density, size in sizes.items():
        image.resize((size, size), Image.Resampling.NEAREST).save(args.output / f"{density}.png")


if __name__ == "__main__":
    main()
