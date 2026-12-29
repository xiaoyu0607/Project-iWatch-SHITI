import json
from pathlib import Path
root = Path(__file__).parent
seed = json.loads((root/'Watch/bank.json').read_text(encoding='utf8'))
(root/'preview.html').write_text((root/'preview.template').read_text(encoding='utf8').replace('__BANK__',json.dumps(seed,ensure_ascii=False).replace('<',r'\u003c')),encoding='utf8')
