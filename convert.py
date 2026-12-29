"""Extract numbered Chinese practice questions, preserving uncertain rows for review."""
import argparse
import json
import re
from pathlib import Path

NUMBER = re.compile(r'^\s*(?:第\s*(\d+)\s*题\s*[:：]?|(\d+)\s*(?:[、．)）]|\.(?!\d)))\s*(.*)$')
ANSWER = re.compile(r'【(?:参考|正确)?答案】\s*[:：]?|(?:参考|正确)?答案\s*[:：]')
HEADER = re.compile(r'^(?:[一二三四五六七八九十]+[、.．])?\s*(单项选择|多项选择|单选|多选|选择|填空|判断|简答|其他)题\s*$')


def extract(path):
    if path.suffix.lower() == '.docx':
        from docx import Document
        from docx.text.paragraph import Paragraph
        doc = Document(path)
        parts = []
        for part in doc.iter_inner_content():
            if isinstance(part, Paragraph):
                parts.append(part.text)
            else:
                for row in part.rows:
                    parts.append(' '.join(cell.text for cell in row.cells))
        return '\n'.join(parts)
    if path.suffix.lower() == '.pdf':
        import pdfplumber
        with pdfplumber.open(path) as pdf:
            pages = [page.extract_text() or '' for page in pdf.pages]
            if any(not p.strip() for p in pages):
                raise ValueError("存在无文字页，请先做 OCR 并检查识别结果。")
            return '\n'.join(pages)
    if path.suffix.lower() == '.txt':
        return path.read_text(encoding='utf-8-sig')
    raise ValueError('支持 .docx、.pdf 或 UTF-8 .txt')


def parse(text):
    kind, current, tail = '', None, False
    rows, warnings, answers = [], [], {}
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        if re.fullmatch(r'(参考)?答案(汇总)?[:：]?', line) and not line.endswith(('：',':')):
            tail, current = True, None
            continue
        if tail:
            match = NUMBER.match(line)
            if not match:
                warnings.append('未识别答案行：' + line)
                continue
            a, b, value = match.groups()
            key = a or b
            if key in answers or NUMBER.search(value) or re.search(r'\s\d+[、．.]\s*[A-D对错]',value):
                warnings.append('答案编号重复或一行多题：' + line)
            answers[key] = value
            continue
        section = HEADER.match(line)
        if section:
            kind = section[1] if section[1] in ['判断','填空','简答','其他'] else '选择'
            current = None
            continue
        match = NUMBER.match(line)
        if match:
            a, b, body = match.groups()
            current = [a or b, kind, [body]]
            rows.append(current)
        elif current:
            current[2].append(line)
        else:
            warnings.append('未归入题目：' + line)

    items, seen = [], set()
    for number, kind, lines in rows:
        parts = ANSWER.split('\n'.join(lines))
        stem = parts[0].strip()
        if len(parts) > 2 or (len(parts) > 1 and number in answers):
            warnings.append('多个答案标记：' + number)
        if number in seen and answers:
            warnings.append('题号重复，无法可靠匹配卷末答案：' + number)
        seen.add(number)
        answer = parts[1].strip() if len(parts) > 1 else answers.get(number, '')
        if not stem or not answer:
            warnings.append('缺题干或答案：' + number)
        if not kind:
            if re.search(r'A[.、．)）].*B[.、．)）]', stem, re.S):
                kind = '选择'
            elif re.search(r'_{2,}|（\s*）',stem):
                kind = '填空'
            elif answer in ['对','错','正确','错误','√','×']:
                kind = '判断'
            else:
                kind = '其他'
        items.append(dict(kind=kind, stem=stem, answer=answer, topic='', keys=''))
    if not items:
        warnings.append('没有识别到题号，请检查编号是否为可复制的文字。')
    if answers.keys() - seen:
        warnings.append('存在无对应题目的答案。')
    return items, warnings


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('source',type=Path)
    parser.add_argument('course')
    parser.add_argument('output',type=Path)
    args = parser.parse_args()
    if not args.course.strip() or args.output.suffix.lower() != '.json':
        parser.error('请提供课程名和新的 .json 输出路径')
    items, warnings = parse(extract(args.source))
    if warnings:
        raise SystemExit('请复核，未写入题库。\n' + '\n'.join(warnings[:20]))
    with args.output.open('x',encoding='utf8') as file:
        json.dump([dict(name=args.course,items=items)],file,ensure_ascii=False,indent=2)
    print(f'已提取 {len(items)} 题。请在预览中逐题核对选项、公式和答案。')


if __name__ == '__main__':
    main()
