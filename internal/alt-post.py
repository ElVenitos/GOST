# -*- coding: utf-8 -*-
# alt-post.py <docx>  -- post-processes a pandoc-produced DOCX for the "alt" style:
#   * every table row: cantSplit (row never breaks across pages)
#   * first row of every table: tblHeader (header repeats on page break)
#   * zebra striping: body rows at odd positions get fill F7F9FC
#   * every cell: vertical centering
# Runs only for the alt style; the GOST style output is untouched.
import re, sys, zipfile, os

path = sys.argv[1]

def fix_table(tbl_xml):
    rows = re.findall(r'<w:tr(?: [^>]*)?>.*?</w:tr>', tbl_xml, re.S)
    if not rows:
        return tbl_xml
    out_rows = []
    for idx, row in enumerate(rows):
        # trPr: cantSplit for all, tblHeader for the first row
        if '<w:trPr>' in row:
            trpr_new = row[row.index('<w:trPr>'):row.index('</w:trPr>') + len('</w:trPr>')]
            inner = trpr_new[len('<w:trPr>'):-len('</w:trPr>')]
            if '<w:cantSplit/>' not in inner:
                inner = '<w:cantSplit/>' + inner
            if idx == 0 and '<w:tblHeader/>' not in inner:
                inner = inner + '<w:tblHeader/>'
            row = row.replace(trpr_new, '<w:trPr>' + inner + '</w:trPr>')
        else:
            inner = '<w:cantSplit/>' + ('<w:tblHeader/>' if idx == 0 else '')
            m = re.match(r'(<w:tr(?: [^>]*)?>)', row)
            row = m.group(1) + '<w:trPr>' + inner + '</w:trPr>' + row[m.end():]
        # cells: vAlign center + zebra shading (body rows only, odd offset)
        shade = '<w:shd w:val="clear" w:color="auto" w:fill="F7F9FC"/>' if (idx > 0 and idx % 2 == 1) else ''
        def fix_cell(cm):
            cell = cm.group(0)
            tcpr = '<w:tcPr>' + (shade) + '<w:vAlign w:val="center"/></w:tcPr>'
            if '<w:tcPr>' in cell:
                # shd must follow tcW in OOXML element order; fall back to right
                # after <w:tcPr> when there is no tcW.
                m_tcw = re.search(r'<w:tcW[^>]*/>', cell)
                if m_tcw and shade:
                    cell = cell[:m_tcw.end()] + shade + cell[m_tcw.end():]
                elif shade:
                    cell = cell.replace('<w:tcPr>', '<w:tcPr>' + shade, 1)
                if '<w:vAlign' not in cell:
                    cell = cell.replace('</w:tcPr>', '<w:vAlign w:val="center"/></w:tcPr>', 1)
            else:
                cell = cell.replace('<w:tc>', '<w:tc>' + tcpr, 1)
            return cell
        row = re.sub(r'<w:tc>.*?</w:tc>', fix_cell, row, flags=re.S)
        out_rows.append(row)
    # replace rows one by one (they are unique enough in order)
    new_tbl = tbl_xml
    for old, new in zip(rows, out_rows):
        new_tbl = new_tbl.replace(old, new, 1)
    return new_tbl

zin = zipfile.ZipFile(path, 'r')
items = zin.infolist()
data_map = {}
for it in items:
    data_map[it.filename] = zin.read(it.filename)
zin.close()

doc = data_map['word/document.xml'].decode('utf-8')
doc = re.sub(r'<w:tbl>.*?</w:tbl>', lambda m: fix_table(m.group(0)), doc, flags=re.S)
data_map['word/document.xml'] = doc.encode('utf-8')

zout = zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED)
for it in items:
    zout.writestr(it, data_map[it.filename])
zout.close()
print('alt-post: tables processed')