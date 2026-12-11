# -*- coding: utf-8 -*-
r"""
add_titlepage.py — вставляет титульный лист в сгенерированный DOCX.

Использование: python add_titlepage.py <отчет.docx> [gost-settings.json]
Читает настройки титульника из JSON, подставляет значения в
internal\titlepage-skeleton.xml (рядом со скриптом), вставляет блок в начало тела документа
и добавляет разрыв страницы после титульника (чтобы содержание/оглавление
начинались со следующей страницы).
Если titlepage.enabled = false — файл не трогает.
"""
import json, re, sys, zipfile, os
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape as xml_escape

DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INTERNAL = os.path.join(DIR, 'internal')
if len(sys.argv) < 2:
    sys.stderr.write('usage: add_titlepage.py <otchet.docx> [gost-settings.json]\n')
    sys.exit(2)
DOCX = sys.argv[1]
SETTINGS = sys.argv[2] if len(sys.argv) > 2 else os.path.join(DIR, 'gost-settings.json')
SKELETON = os.path.join(INTERNAL, 'titlepage-skeleton.xml')

with open(SETTINGS, encoding='utf-8-sig') as f:
    cfg = json.load(f).get('titlepage', {})

if not cfg.get('enabled', False):
    print('titlepage: disabled in settings, skip')
    sys.exit(0)

with open(SKELETON, encoding='utf-8') as f:
    block = f.read()

def esc(v):
    return xml_escape('' if v is None else str(v), {'"': '&quot;', "'": '&apos;'})

tokens = {
    'HEADER1': cfg.get('header1'),
    'HEADER2': cfg.get('header2'),
    'HEADER3': cfg.get('header3'),
    'HEADER4': cfg.get('header4'),
    'INSTITUTE': cfg.get('institute'),
    'DEPARTMENT': cfg.get('department'),
    'WORK_TITLE': cfg.get('work_title'),
    'DISCIPLINE': cfg.get('discipline'),
    'TEACHER': cfg.get('teacher'),
    'STUDENT': cfg.get('student'),
    'GROUP': cfg.get('group'),
    'CITY': cfg.get('city'),
    'YEAR': cfg.get('year'),
}
for k, v in tokens.items():
    block = block.replace('{{%s}}' % k, esc(v))

# разрыв страницы после титульника: содержание — со следующей страницы.
# Абзац сделан сверхнизким (exact 20 twips), чтобы он влезал в хвост
# первой страницы и не создавал пустой лист между титульником и содержанием.
block += ('<w:p><w:pPr><w:spacing w:before="0" w:after="0" w:line="20" w:lineRule="exact"/>'
          '<w:rPr><w:sz w:val="2"/><w:szCs w:val="2"/></w:rPr></w:pPr>'
          '<w:r><w:rPr><w:sz w:val="2"/><w:szCs w:val="2"/></w:rPr><w:br w:type="page"/></w:r></w:p>')

with zipfile.ZipFile(DOCX) as z:
    names = z.namelist()
    data = {n: z.read(n) for n in names}

doc = data['word/document.xml'].decode('utf-8')
rels = data['word/_rels/document.xml.rels'].decode('utf-8')

# новый уникальный rId для эмблемы
ids = [int(m) for m in re.findall(r'Id="rId(\d+)"', rels)]
new_id = 'rId%d' % (max(ids) + 1 if ids else 1)
block = block.replace('{{EMBED_ID}}', new_id)
assert '{{' not in block, 'unreplaced token in skeleton'

emblem = cfg.get('emblem') or os.path.join(INTERNAL, 'emblem.png')
if not os.path.isabs(emblem):
    emblem = os.path.join(DIR, emblem)
with open(emblem, 'rb') as f:
    png = f.read()

rel = ('<Relationship Id="%s" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
       'Target="media/gost_emblem.png"/>') % new_id
if '</Relationships>' in rels:
    rels = rels.replace('</Relationships>', rel + '</Relationships>')
else:
    rels = rels.replace('/>', '>' + rel + '</Relationships>')

marker = '<w:body>'
i = doc.index(marker) + len(marker)
doc = doc[:i] + block + doc[i:]

# проверка корректности XML
ET.fromstring(doc)
ET.fromstring(rels)

data['word/document.xml'] = doc.encode('utf-8')
data['word/_rels/document.xml.rels'] = rels.encode('utf-8')
data['word/media/gost_emblem.png'] = png

# [Content_Types].xml должен объявлять png, иначе Word просит "восстановить" документ
ct = data['[Content_Types].xml'].decode('utf-8')
if 'Extension="png"' not in ct:
    ct = ct.replace('</Types>', '<Default Extension="png" ContentType="image/png"/></Types>')
    ET.fromstring(ct)
    data['[Content_Types].xml'] = ct.encode('utf-8')

tmp = DOCX + '.tmp'
with zipfile.ZipFile(tmp, 'w', zipfile.ZIP_DEFLATED) as z:
    for n in names:
        z.writestr(n, data[n])
    if 'word/media/gost_emblem.png' not in names:
        z.writestr('word/media/gost_emblem.png', png)
os.replace(tmp, DOCX)
print('titlepage: inserted (%s, emblem %s)' % (DOCX, os.path.basename(emblem)))