import { test } from "node:test"
import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { JSDOM } from "jsdom"

// Stimulus以外のDOM・通信処理を、実際のコントローラーから直接検証する。
const source = (await readFile(new URL("../../app/javascript/controllers/validation_controller.js", import.meta.url), "utf8"))
  .replace('import { Controller } from "@hotwired/stimulus"', 'class Controller {}')
const { default: Validation } = await import("data:text/javascript;base64," + Buffer.from(source).toString("base64"))
function setup() {
  const dom = new JSDOM(`<form action="http://localhost/submissions/export">
    <input type="hidden" name="authenticity_token" value="csrf-test">
    <input name="submitter[ab_names]" value="Example, T." aria-describedby="author-hint">
    <details open><summary>Feature</summary><input name="features[9][qualifiers][note][value]" value="Keep me"></details>
    <button type="submit">生成</button><button type="submit" formaction="http://localhost/submissions/feature_template">CSV</button>
    <div data-validation-target="result" tabindex="-1"></div></form>`, { url: "http://localhost/submissions/current" })
  globalThis.document = dom.window.document
  globalThis.FormData = dom.window.FormData
  globalThis.window = dom.window
  const form = document.querySelector("form")
  const controller = new Validation()
  controller.element = form
  controller.resultTarget = form.querySelector("[data-validation-target=result]")
  controller.connect()
  const submit = (button = form.querySelector("button")) => controller.submit({ preventDefault() {}, submitter: button })
  return { dom, form, controller, submit }
}
function reply(body, status=422) {
  return { ok: status < 400, status, redirected: false, headers: new Headers({"Content-Type":"application/json"}), json: async () => body }
}
const errorBody = { valid:false, html:'<ul class="errors"><li><a href="#" data-field-name="submitter[ab_names]">修正</a></li></ul>',
  issues:[{ target:'submitter[ab_names]', message:'<script>bad</script> 著者名を修正', value:'Example, T.' }] }

test("エラー表示と再検証で入力DOM・Feature・開閉状態を保持し、欄へ移動できる", async () => {
  const {form,controller,submit}=setup()
  const author=form.elements.namedItem('submitter[ab_names]'), feature=form.querySelector('details')
  globalThis.fetch=async (url,options) => { assert.equal(options.headers.Accept,'application/json'); assert.equal(options.body.get('authenticity_token'),'csrf-test'); return reply(errorBody) }
  await submit()
  assert.equal(form.elements.namedItem('submitter[ab_names]'),author)
  assert.equal(form.querySelector('details'),feature)
  assert(feature.open)
  assert.equal(author.getAttribute('aria-invalid'),'true')
  assert.equal(form.querySelectorAll('script').length,0)
  assert(form.textContent.includes('<script>bad</script>'))
  controller.focusField({preventDefault(){},target:controller.resultTarget.querySelector('a')})
  assert.equal(document.activeElement,author)
  author.value='Example,T.'
  controller.changed()
  globalThis.fetch=async()=>reply({valid:true,issues:[],html:'<a download href="/ok">ANN</a>'},200)
  await submit()
  assert(controller.resultTarget.querySelector('a[download]'))
  assert.equal(author.getAttribute('aria-invalid'),null)
  assert.equal(author.getAttribute('aria-describedby'),'author-hint')
  assert.equal(feature.querySelector('input').value,'Keep me')
})

test("検証中の二重送信を止め、編集後の古い結果を表示しない", async()=>{
  const {form,controller,submit}=setup()
  let finish,calls=0
  globalThis.fetch=()=>{calls++;return new Promise(resolve=>finish=resolve)}
  const pending=submit()
  await submit()
  assert.equal(calls,1)
  assert(form.querySelector('button').disabled)
  form.elements.namedItem('submitter[ab_names]').value='Edited'
  controller.changed()
  finish(reply({valid:true,issues:[],html:'<a download>old</a>'},200))
  await pending
  assert.equal(controller.resultTarget.querySelector('a[download]'),null)
  assert.match(controller.resultTarget.textContent,/再検証/)
  assert.equal(form.querySelector('button').disabled,false)
})

test("通信失敗や予期しないHTML応答でも入力を残し再送できる",async()=>{
  const {form,controller,submit}=setup()
  for(const failure of ['network','html','redirect']){
    globalThis.fetch=async()=>{
      if(failure==='network')throw new Error('offline')
      return {ok:true,status:200,redirected:failure==='redirect',headers:new Headers({'Content-Type':'text/html'})}
    }
    await submit()
    assert.match(controller.resultTarget.textContent,/入力.*保持/)
    assert.equal(form.elements.namedItem('submitter[ab_names]').value,'Example, T.')
    assert.equal(form.querySelector('button').disabled,false)
  }
})

test("Feature用CSVも同じ画面で保存でき、取得先を取り違えない",async()=>{
  const {form,controller,submit}=setup()
  let clicked=false
  globalThis.URL.createObjectURL=()=> 'blob:test'
  globalThis.URL.revokeObjectURL=()=>{}
  window.HTMLAnchorElement.prototype.click=function(){clicked=this.download==='feature_columns.csv'}
  globalThis.fetch=async(url)=>{
    assert.equal(url,'http://localhost/submissions/feature_template')
    return {ok:true,status:200,redirected:false,headers:new Headers({'Content-Disposition':'attachment; filename="feature_columns.csv"','Content-Type':'text/csv'}),blob:async()=>new Blob(['a,b'])}
  }
  await submit(form.querySelectorAll('button')[1])
  assert(clicked)
  assert.match(controller.resultTarget.textContent,/CSV/)
  assert.equal(form.elements.namedItem('submitter[ab_names]').value,'Example, T.')
})
