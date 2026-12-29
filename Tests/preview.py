from pathlib import Path
from playwright.sync_api import sync_playwright
import json
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/chromium',args=['--no-sandbox'])
    page=b.new_page(viewport={"width":1140,"height":760})
    errors=[]
    page.on("pageerror",lambda e:errors.append(e))
    page.set_content(Path('preview.html').read_text())
    page.set_default_timeout(2000)
    page.screenshot(path='/tmp/home.png')
    def click(t):
        page.get_by_text(t,exact=True).first.click()
    click('涨价 需求')
    page.screenshot(path='/tmp/results.png')
    assert '需求价格弹性' in page.locator('#results button').first.inner_text()
    page.locator('#results button').first.click()
    page.locator('#screen button').first.click()
    click('看答案')
    assert '绝对值' in page.locator('.gold').inner_text()
    click('填空 ＋ 含数字')
    assert page.locator('#results button').count()==2
    page.get_by_role('searchbox').fill('上涨 １０')
    assert page.locator('#results button').count()==1
    click('电影票')
    page.locator('#results button').first.click()
    click('编辑 / 补知识点')
    page.fill('#topic','票价与收益')
    click('保存')
    page.click('#back')
    assert '票价与收益' in page.locator('#results').inner_text()
    click('全部课程')
    page.fill('#name','数学')
    click('＋ 创建课程')
    click('＋ 录入题目')
    page.fill('#stem','1+1=?')
    page.fill('#answer','2')
    click('保存')
    with page.expect_download() as dl:click('导出题库')
    assert json.loads(dl.value.path().read_text())[-1]['items'][0]['answer']=='2'
    page.set_input_files('#file','Watch/bank.json')
    page.wait_for_selector('text=微观经济学（导入）')
    page.set_viewport_size({'width':375,'height':760})
    click('电影票')
    assert page.evaluate('document.body.scrollWidth<=innerWidth')
    click('粘贴题目')
    page.fill('#newname','高数')
    page.fill('#raw','1. 测试缺答案')
    page.click('#submit')
    assert '答案' in page.locator('#problem').inner_text()
    page.fill('#raw','1. 一阶导数为 0 一定是极值点。\n答案：错误\n2. x 的导数为 ____。\n答案：1')
    page.click('#submit')
    assert page.locator('#results button').count()==2
    with page.expect_download() as dl:click('仅导出当前课')
    exported=json.loads(dl.value.path().read_text())
    assert len(exported)==1 and exported[0]['items'][1]['kind']=='填空'
    assert not errors,errors
    print('Browser tests passed')
    b.close()
