"""Build the private 0.1.4.8 slot cabinet mod against each selected installed game."""

import argparse
import json
import mmap
from pathlib import Path
import shutil
import struct
import subprocess

HERE = Path(__file__).resolve().parent
from pe_tools import (ORIGINAL_SHA256, SELECTOR_SHA256, PE,
                           align, assert_no_relocations, make_variant,
                           pe_checksum, sha256)

MODEL_PATH = 'models/map/quarry/paydirt-cabinet.glb'
CARD_PATH = 'ui/store-cards/paydirt-cabinet.png'


def read_modules(paths):
    hooks = []
    sources = []
    symbols = {}
    for path in paths:
        module = json.loads(path.read_text())
        hooks.extend(module.get('hooks', ()))
        for name, address in module.get('symbols', {}).items():
            if name in symbols and symbols[name] != address:
                raise ValueError(f'Conflicting address for {name}')
            symbols[name] = address
        for source in module['sources']:
            sources.append((path.parent / source).resolve(strict=True))
    return hooks, sources, symbols


def assemble(model, card, sources, symbols, code_va, work):
    model_bytes = model.read_bytes()
    assert model_bytes[:4] == b'glTF' and struct.unpack_from('<I', model_bytes, 8)[0] == len(model_bytes)
    assets = [(model.name, MODEL_PATH, model.resolve())]
    if card:
        from PIL import Image
        with Image.open(card) as image:
            assert image.format == 'PNG' and image.size == (768, 432)
            image.verify()
        assets.append((card.name, CARD_PATH, card.resolve()))
    model_asm = work / 'models.S'
    lines = ['.section .paydirt_models,"a",@progbits', '.p2align 3',
             '.global quarry_asset_table, quarry_asset_table_end', 'quarry_asset_table:']
    for i, (name, key, path) in enumerate(assets):
        lines.extend([f'.Lrecord{i}:', f'.quad .Lpath{i}-.Lrecord{i}, {len(key)}',
                      f'.quad quarry_glb{i}_start-.Lrecord{i}, quarry_glb{i}_end-quarry_glb{i}_start'])
    lines.append('quarry_asset_table_end:')
    for i, (name, key, path) in enumerate(assets):
        lines.extend([f'.Lpath{i}:', '.ascii ' + json.dumps(key), '.p2align 4',
                      f'.global quarry_glb{i}_start, quarry_glb{i}_end', f'quarry_glb{i}_start:',
                      '.incbin ' + json.dumps(str(path)), f'quarry_glb{i}_end:'])
    lines.append('.section .note.GNU-stack,"",@progbits')
    model_asm.write_text('\n'.join(lines) + '\n')

    script = work / 'paydirt.ld'
    externs = '\n'.join(f'{symbol} = {va:#x};' for symbol, va in symbols.items())
    script.write_text(externs + f'''
SECTIONS {{
 . = {code_va:#x};
 .cptcode : {{ *(.train_code) *(.text*) *(.rodata*) }}
 . = ALIGN(0x1000);
 .cptbody : {{ *(.paydirt_models) }}
 . = ALIGN(0x1000);
 .cptdata : {{ *(.train_data) *(.data*) *(.bss*) *(COMMON) }}
 /DISCARD/ : {{ *(.note*) *(.comment*) *(.eh_frame*) *(.gnu*) }}
}}
''')
    cflags = ['-std=c11', '-O2', '-ffreestanding', '-fno-builtin', '-fPIC', '-fno-plt',
              '-fno-asynchronous-unwind-tables', '-fno-unwind-tables', '-fno-stack-protector',
              '-fno-reorder-blocks-and-partition', '-mno-red-zone',
              '-maccumulate-outgoing-args', '-ffp-contract=off']
    objects = []
    for i, source in enumerate([*sources, model_asm]):
        obj = work / f'module{i}.o'
        subprocess.run(['gcc', *(cflags if source.suffix == '.c' else ()),
                        '-Wa,-I,' + str(source.parent), '-c',
                        str(source), '-o', str(obj)], check=True)
        objects.append(obj)
    elf = work / 'paydirt.elf'
    subprocess.run(['ld', '--no-undefined', '--entry=train_reader', '-T', str(script), '-o',
                    str(elf), *(str(obj) for obj in objects)], check=True)
    names = {}
    for line in subprocess.check_output(['nm', '--defined-only', str(elf)], text=True).splitlines():
        fields = line.split()
        if len(fields) == 3:
            names[fields[2]] = int(fields[0], 16)
    sections = {}
    for section in ('.cptcode', '.cptbody', '.cptdata'):
        output = work / (section + '.bin')
        subprocess.run(['objcopy', '-O', 'binary', '--only-section=' + section,
                        str(elf), str(output)], check=True)
        sections[section] = output.read_bytes()
        assert len(sections[section]) > 0
    return names, sections, assets


def build(kind, source_path, model, card, modules, work):
    work.mkdir(parents=True, exist_ok=True)
    expected = {'original': (ORIGINAL_SHA256, 6), 'menu-selector': (SELECTOR_SHA256, 8)}
    expected_hash, count = expected[kind]
    with source_path.open('rb') as stream:
        source_bytes = mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ)
    if sha256(source_bytes) != expected_hash:
        raise ValueError(f'The supplied {kind} executable does not match Groundwork 0.1.4.8.')
    pe = PE(source_bytes)
    assert (pe.n_sections, pe.base, pe.raw_align, pe.section_align) == (count, 0x140000000, 0x200, 0x1000)

    hooks, sources, externs = read_modules(modules)
    va = pe.base + pe.image_size
    names, sections, assets = assemble(model, card, sources, externs, va, work)
    spans = []
    edits = []

    def replace_at(offset, data):
        assert 0 <= offset <= len(source_bytes) - len(data)
        assert all(offset + len(data) <= start or offset >= start + size for start, size in spans)
        spans.append((offset, len(data)))
        edits.append((offset, data))

    def write_u32(offset, value):
        replace_at(offset, struct.pack('<I', value))

    for hook in hooks:
        va_site = hook['address']
        offset = pe.offset(va_site)
        before = bytes.fromhex(hook['original'])
        assert len(before) >= 5
        assert source_bytes[offset:offset + len(before)] == before, hook['symbol']
        transfer = hook.get('transfer', 'jump')
        if transfer == 'call':
            assert before[0] == 0xe8 and len(before) == 5, hook['symbol']
            opcode = b'\xe8'
        elif transfer in ('jump', 'jmp'):
            opcode = b'\xe9'
        else:
            raise ValueError(f'Unknown transfer {transfer}')
        jump = opcode + struct.pack('<i', names[hook['symbol']] - (va_site + 5))
        replace_at(offset, jump.ljust(len(before), b'\x90'))

    certificate = pe.optional + 112 + 4 * 8
    start, cert_size = struct.unpack_from('<II', source_bytes, certificate)
    assert start == max(off + size for _, _, size, off in pe.sections.values())
    assert start + cert_size == len(source_bytes)
    headers = b''
    payload = bytearray()
    model_offsets = []
    asset_meta = []
    file_models = []
    raw_sizes = []
    for section_name, flags in [('.cptcode', 0x60000020), ('.cptbody', 0x40000040), ('.cptdata', 0xc0000040)]:
        raw = sections[section_name]
        raw_size = align(len(raw), pe.raw_align)
        file_start = start + len(payload)
        headers += pe.section(section_name, len(raw), va, raw_size, file_start, flags)
        if section_name == '.cptbody':
            for i, (file_name, asset_path, source) in enumerate(assets):
                model_bytes = source.read_bytes()
                begin = names[f'quarry_glb{i}_start'] - va
                end = names[f'quarry_glb{i}_end'] - va
                assert begin >= 0 and end <= len(raw) and raw[begin:end] == model_bytes
                file_models.append(model_bytes)
                model_offsets.append(file_start + begin)
                asset_meta.append(dict(assetFile=file_name, assetPath=asset_path,
                                       assetSha256=sha256(model_bytes)))
        va = align(va + len(raw), pe.section_align)
        payload.extend(raw.ljust(raw_size, b'\0'))
        raw_sizes.append(raw_size)
    header_start = pe.table + 40 * pe.n_sections
    assert header_start + len(headers) <= pe.header_size
    assert not any(source_bytes[header_start:header_start+len(headers)])
    replace_at(header_start, headers)
    replace_at(pe.header + 6, struct.pack('<H', pe.n_sections + len(sections)))
    write_u32(pe.optional + 4, struct.unpack_from('<I', source_bytes, pe.optional + 4)[0] + raw_sizes[0])
    write_u32(pe.optional + 8, struct.unpack_from('<I', source_bytes, pe.optional + 8)[0] + sum(raw_sizes[1:]))
    write_u32(pe.optional + 56, va - pe.base)
    write_u32(certificate, start + len(payload))
    assert_no_relocations(pe, spans)
    fixture = work / 'game-paydirt-slots.exe'
    pending = work / 'game-paydirt-slots.building'
    with source_path.open('rb') as src, pending.open('w+b') as dest:
        shutil.copyfileobj(src, dest)
        dest.seek(start)
        dest.write(payload)
        dest.write(source_bytes[start:])
        for offset, value in edits:
            dest.seek(offset)
            dest.write(value)
        dest.flush()
        with mmap.mmap(dest.fileno(), 0) as result:
            checksum = pe.optional + 64
            struct.pack_into('<I', result, checksum, pe_checksum(result, checksum))
            spans.append((checksum, 4))
            assert result[start + len(payload):] == source_bytes[start:]
            variant = make_variant(kind, source_bytes, result, spans, start, model_offsets, file_models)
    source_bytes.close()
    variant['embeddedReadsRva'] = names['train_reader_polls'] - pe.base
    (work / 'symbols.json').write_text(json.dumps(names, indent=2) + '\n')
    pending.replace(fixture)
    for name, key, source in assets:
        local = work / name
        if local.is_symlink():
            local.unlink()
        local.symlink_to(source)
    print(f'{kind}: {len(hooks)} native changes; the input reconstructs and restores exactly.')
    print(f'Output {variant["outputSize"]} bytes SHA256 {variant["outputSha256"]}.')
    for name, key, source in assets:
        print(f'Embedded {name} for {key}.')
    return asset_meta, [h['symbol'] for h in hooks], variant


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--original', required=True, type=Path)
    p.add_argument('--menu-selector', type=Path)
    p.add_argument('--model', required=True, type=Path)
    p.add_argument('--dealer-card', required=True, type=Path)
    p.add_argument('--work', required=True, type=Path)
    p.add_argument('--extra-module', action='append', type=Path, default=[])
    a = p.parse_args()
    modules = [HERE / name for name in json.loads((HERE / 'module_order.json').read_text())]
    inputs = [('original', a.original)]
    modules += a.extra_module
    if a.menu_selector is not None:
        inputs.append(('menu-selector', a.menu_selector))
    combined = None
    for kind, source_path in inputs:
        assets, hooks, variant = build(kind, source_path, a.model, a.dealer_card, modules, a.work / kind)
        if combined is None:
            combined = dict(gameVersion='0.1.4.8', assets=assets, hooks=hooks, variants=[])
        assert assets == combined['assets'] and hooks == combined['hooks']
        combined['variants'].append(variant)
    stage = a.work / 'Paydirt_Native_Data.building'
    stage.write_text(json.dumps(combined, indent=2) + '\n')
    stage.replace(a.work / 'Paydirt_Native_Data.json')
