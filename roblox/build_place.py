"""Builds Primordia.rbxlx, a Roblox place file you can open straight in Roblox Studio.

    python roblox/build_place.py

It packs every script in roblox/src into the place, in the same layout as default.project.json
(for people who use Rojo instead).
"""
import os
from xml.sax.saxutils import escape

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
OUT = os.path.join(HERE, "Primordia.rbxlx")

_ref = [0]


def ref():
    _ref[0] += 1
    return "RBX%08X" % _ref[0]


def prop(kind, name, value):
    if kind == "bool":
        value = "true" if value else "false"
    return '<%s name="%s">%s</%s>' % (kind, name, escape(str(value)), kind)


def item(cls, name, props=(), children=(), source=None):
    out = ['<Item class="%s" referent="%s"><Properties>' % (cls, ref())]
    out.append(prop("string", "Name", name))
    for p in props:
        out.append(prop(*p))
    if source is not None:
        if "]]>" in source:
            raise ValueError("script contains ]]>: " + name)
        out.append('<ProtectedString name="Source"><![CDATA[%s]]></ProtectedString>' % source)
    out.append("</Properties>")
    out.extend(children)
    out.append("</Item>")
    return "".join(out)


def scripts_in(folder):
    """Turn a folder of .lua files into Script, LocalScript and ModuleScript items."""
    items = []
    for fn in sorted(os.listdir(folder)):
        path = os.path.join(folder, fn)
        if os.path.isdir(path):
            items.append(item("Folder", fn, children=scripts_in(path)))
            continue
        if not fn.endswith(".lua"):
            continue
        with open(path, encoding="utf-8") as f:
            src = f.read()
        if fn.endswith(".server.lua"):
            items.append(item("Script", fn[: -len(".server.lua")], source=src))
        elif fn.endswith(".client.lua"):
            items.append(item("LocalScript", fn[: -len(".client.lua")], source=src))
        else:
            items.append(item("ModuleScript", fn[: -len(".lua")], source=src))
    return items


def main():
    tree = [
        item("Workspace", "Workspace", [("bool", "StreamingEnabled", False)], [item("Terrain", "Terrain", [("bool", "Decoration", True)])]),
        item("Lighting", "Lighting", [
            ("token", "Technology", 4), ("token", "LightingStyle", 0), ("bool", "PrioritizeLightingQuality", True), ("bool", "GlobalShadows", True),
            ("float", "ClockTime", 14.6), ("float", "EnvironmentDiffuseScale", 1), ("float", "EnvironmentSpecularScale", 1), ("float", "Brightness", 2.6),
            ("float", "ShadowSoftness", 0.3), ("Color3uint8", "OutdoorAmbient", 4284900966),
        ]),
        item("Players", "Players", [("bool", "CharacterAutoLoads", False)]),
        item("ReplicatedStorage", "ReplicatedStorage", children=[
            item("Folder", "Primordia", children=scripts_in(os.path.join(SRC, "shared"))),
        ]),
        item("ServerScriptService", "ServerScriptService", children=[
            item("Folder", "PrimordiaServer", children=scripts_in(os.path.join(SRC, "server"))),
        ]),
        item("StarterPlayer", "StarterPlayer", [
            ("float", "CameraMaxZoomDistance", 90),
            ("float", "CameraMinZoomDistance", 4),
        ], [
            item("StarterPlayerScripts", "StarterPlayerScripts", children=[
                item("Folder", "PrimordiaClient", children=scripts_in(os.path.join(SRC, "client"))),
            ]),
        ]),
    ]
    xml = (
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
        + "".join(tree)
        + "</roblox>"
    )
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(xml)
    print("wrote", OUT, len(xml), "bytes")


if __name__ == "__main__":
    main()
