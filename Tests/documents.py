from pathlib import Path
from tempfile import TemporaryDirectory
from docx import Document
from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.cidfonts import UnicodeCIDFont
from convert import parse, extract

lines = ['一、选择题','1. 物体的质量为 2.5 kg，数值为？','A. 2.5','B. 5','答案：A','二、判断题','2、合力为零一定静止。','【答案】错误']
with TemporaryDirectory() as tmp:
    doc = Document()
    pdfmetrics.registerFont(UnicodeCIDFont('STSong-Light'))
    pdf = canvas.Canvas(tmp+'/test.pdf')
    pdf.setFont('STSong-Light',12)
    for i,line in enumerate(lines):
        doc.add_paragraph(line)
        pdf.drawString(60,760-25*i,line)
    doc.save(tmp+'/test.docx')
    pdf.save()
    for ext in ['docx','pdf']:
        items, warnings = parse(extract(Path(tmp)/('test.'+ext)))
        assert not warnings, warnings
        assert [q['answer'] for q in items] == ['A','错误'], items
        assert [q['kind'] for q in items] == ['选择','判断']
        assert '2.5' in items[0]['stem']
assert parse('1. 甲\n2. 乙\n参考答案\n1. 对\n2. 错')[0][1]['answer']=='错'
for bad in ['1. 空','无题号','1. 甲\n1. 乙\n答案\n1. 对','1. 甲\n答案：A\n答案：B']:
    assert parse(bad)[1]
print('Document tests passed')
