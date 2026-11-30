"""Wrap the original cabinet asset in Groundwork's PU-44 body rig."""
import argparse
import json
from pathlib import Path
import struct


def prepare(source, destination):
    asset = source.read_bytes()
    magic, version, size, json_length, kind = struct.unpack_from('<4sIII4s', asset)
    if (magic, version, size, kind) != (b'glTF', 2, len(asset), b'JSON'):
        raise ValueError('Expected a complete GLB 2.0 cabinet file.')
    binary_start = 20 + json_length
    document = json.loads(asset[20:binary_start])
    length, kind = struct.unpack_from('<I4s', asset, binary_start)
    if kind != b'BIN\x00' or binary_start + 8 + length != size:
        raise ValueError('The cabinet GLB must contain a single binary chunk.')
    blob = bytearray(asset[binary_start+8:])
    scene = document['scenes'][document.get('scene', 0)]
    roots = scene['nodes']
    nodes = document['nodes']
    if len(roots) != 1 or nodes[roots[0]]['name'] != 'SlotCabinet':
        raise ValueError('The scene must have one SlotCabinet root.')
    cabinet = roots[0]

    # 1 mm geometry inside the enclosed base keeps the authored rig bindings
    # valid even on a loader that enrolls only mesh-bearing named entities.
    if len(blob) % 4:
        blob.extend(b'\0' * (-len(blob) % 4))
    offset = len(blob)
    blob.extend(struct.pack('<9f9f', 0, 0, 0, .001, 0, 0, 0, .001, 0, 0, 0, 1, 0, 0, 1, 0, 0, 1))
    blob.extend(bytes([5, 5, 5, 255] * 3))
    blob.extend(struct.pack('<3H', 0, 1, 2))
    blob.extend(b'\0' * (-len(blob) % 4))
    mesh_attributes = {}
    views = document['bufferViews']
    accessors = document['accessors']
    for name, start, size, component, vector in (
        ('POSITION', 0, 36, 5126, 'VEC3'),
        ('NORMAL', 36, 36, 5126, 'VEC3'),
        ('COLOR_0', 72, 12, 5121, 'VEC4'),
    ):
        view_index = len(views)
        views.append(dict(buffer=0, byteOffset=offset + start, byteLength=size, target=34962))
        accessor = dict(bufferView=view_index, componentType=component, count=3, type=vector)
        if name == 'POSITION':
            accessor.update(min=[0, 0, 0], max=[.001, .001, 0])
        if name == 'COLOR_0':
            accessor['normalized'] = True
        mesh_attributes[name] = len(accessors)
        accessors.append(accessor)
    index_view = len(views)
    views.append(dict(buffer=0, byteOffset=offset + 84, byteLength=6, target=34963))
    index = len(accessors)
    accessors.append(dict(bufferView=index_view, componentType=5123, count=3, type='SCALAR'))
    mesh = len(document['meshes'])
    document['meshes'].append(dict(name='Cabinet rig anchors', primitives=[dict(attributes=mesh_attributes, indices=index)]))

    body_mesh = len(nodes)
    nodes.append(dict(name='Body_AmericanPickup', mesh=mesh, children=[cabinet]))
    body = len(nodes)
    nodes.append(dict(name='OldPickupBody', children=[body_mesh]))
    wheel_nodes = []
    for name in ('WheelLeftFront', 'WheelRightFront', 'WheelLeftRear', 'WheelRightRear'):
        wheel_nodes.append(len(nodes))
        nodes.append(dict(name=name, mesh=mesh, scale=[.001, .001, .001]))
    for name in ('old_pickup_steering_column', 'old_pickup_steering_wheel'):
        nodes[body_mesh]['children'].append(len(nodes))
        nodes.append(dict(name=name, mesh=mesh, scale=[.001, .001, .001]))
    scene['nodes'] = [len(nodes)]
    nodes.append(dict(name='Paydirt cabinet mount', children=[body, *wheel_nodes]))
    document['buffers'][0]['byteLength'] = len(blob)
    scene['name'] = 'Paydirt Slot Machine'

    json_chunk = json.dumps(document, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    json_chunk += b' ' * (-len(json_chunk) % 4)
    blob += b'\0' * (-len(blob) % 4)
    size = 28 + len(json_chunk) + len(blob)
    destination.write_bytes(
        struct.pack('<4sIII4s', b'glTF', 2, size, len(json_chunk), b'JSON')
        + json_chunk + struct.pack('<I4s', len(blob), b'BIN\0') + blob
    )


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('destination', type=Path)
    args = parser.parse_args()
    prepare(args.source, args.destination)
