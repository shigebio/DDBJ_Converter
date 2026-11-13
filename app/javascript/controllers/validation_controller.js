import { Controller } from "@hotwired/stimulus"

// 入力フォームは置換せず、検証結果だけを更新する。
export default class extends Controller {
  static targets = ["result"]

  connect() {
    this.revision = 0
    this.busy = false
    this.inline = []
  }

  disconnect() {
    this.request?.abort()
  }

  changed() {
    this.revision += 1
    this.clearInline()
    this.resultTarget.textContent = "入力が変更されました。再検証してからファイルを保存してください。"
  }

  clearInline() {
    for (const {control, note, describedBy} of this.inline) {
      control.removeAttribute("aria-invalid")
      if (describedBy === null) control.removeAttribute("aria-describedby")
      else control.setAttribute("aria-describedby", describedBy)
      note.remove()
    }
    this.inline = []
  }

  async submit(event) {
    event.preventDefault()
    if (this.busy) return
    const form = this.element
    const button = event.submitter
    const action = button?.getAttribute("formaction") || form.action
    const body = new FormData(form)
    const revision = this.revision
    const controls = Array.from(form.querySelectorAll('button[type="submit"], input[type="submit"]'))
      .map(control => [control, control.disabled])
    this.busy = true
    this.clearInline()
    this.resultTarget.textContent = "検証中です…"
    form.setAttribute("aria-busy", "true")
    controls.forEach(([control]) => { control.disabled = true })
    this.request = new AbortController()
    const timeout = setTimeout(() => this.request.abort(), 60000)
    try {
      const response = await fetch(action, {
        method: "POST", body, credentials: "same-origin", redirect: "error",
        headers: { Accept: "application/json", "X-Requested-With": "XMLHttpRequest" },
        signal: this.request.signal
      })
      if (response.redirected) throw new Error("Unexpected redirect")
      if (response.ok && response.headers.get("Content-Disposition")?.startsWith("attachment")) {
        const blob = await response.blob()
        if (revision !== this.revision) return this.showChanged()
        const url = URL.createObjectURL(blob)
        const link = document.createElement("a")
        link.href = url
        link.download = "feature_columns.csv"
        document.body.append(link)
        link.click()
        link.remove()
        setTimeout(() => URL.revokeObjectURL(url), 1000)
        this.resultTarget.textContent = "Feature用CSVを保存しました。元の入力内容は保持しています。"
      } else {
        if (![200, 422, 409].includes(response.status) || !response.headers.get("Content-Type")?.includes("application/json")) throw new Error("Unexpected response")
        const data = await response.json()
        if (typeof data.html !== "string" || !Array.isArray(data.issues)) throw new Error("Invalid feedback")
        if (revision !== this.revision) return this.showChanged()
        // HTMLはサーバーのERBでエスケープ済み。フォームや入力DOMは変更しない。
        this.resultTarget.innerHTML = data.html
        this.showInline(data.issues)
      }
      this.resultTarget.focus()
    } catch (_error) {
      this.resultTarget.textContent = "検証結果を取得できませんでした。入力内容は保持しています。接続を確認して再検証してください。"
      this.resultTarget.focus()
    } finally {
      clearTimeout(timeout)
      this.busy = false
      form.removeAttribute("aria-busy")
      controls.forEach(([control, disabled]) => { control.disabled = disabled })
    }
  }

  showChanged() {
    this.resultTarget.textContent = "検証中に入力が変更されました。現在の入力で再検証してください。"
  }

  showInline(issues) {
    const used = new Set()
    for (const issue of issues) {
      const control = this.element.elements.namedItem(issue.target || "")
      if (!control || !control.setAttribute || used.has(control)) continue
      used.add(control)
      const note = document.createElement("p")
      note.id = "validation-error-" + this.inline.length
      note.className = "field-error"
      note.textContent = issue.message
      const describedBy = control.getAttribute("aria-describedby")
      control.setAttribute("aria-invalid", "true")
      control.setAttribute("aria-describedby", [describedBy, note.id].filter(Boolean).join(" "))
      control.insertAdjacentElement("afterend", note)
      this.inline.push({ control, note, describedBy })
    }
  }

  focusField(event) {
    const link = event.target.closest?.("[data-field-name]")
    if (!link || !this.resultTarget.contains(link)) return
    const control = this.element.elements.namedItem(link.dataset.fieldName)
    if (!control?.focus) return
    event.preventDefault()
    for (let parent = control.parentElement; parent; parent = parent.parentElement) {
      if (parent.tagName === "DETAILS") parent.open = true
    }
    control.scrollIntoView?.({ block: "center", behavior: "smooth" })
    control.focus({ preventScroll: true })
  }
}
