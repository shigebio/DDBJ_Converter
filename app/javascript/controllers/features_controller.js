import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["kind", "list", "template", "add", "status"]

  connect() {
    this.nextIndex = Math.max(0, ...Array.from(this.listTarget.querySelectorAll("[data-feature-index]"),
      node => Number(node.dataset.featureIndex) + 1))
    this.addTarget.disabled = false
    this.updateStatus()
  }

  add() {
    const type = this.kindTarget.value
    const source = this.templateTargets.find(node => node.dataset.kind === type)
    if (!source) return
    if (this.listTarget.children.length >= 100) {
      this.statusTarget.textContent = "Featureは100件まで追加できます。"
      return
    }
    const index = String(this.nextIndex++)
    const fragment = source.content.cloneNode(true)
    const card = fragment.querySelector(".feature-card")
    card.dataset.featureIndex = index
    const ordinal = Array.from(this.listTarget.children).filter(node => node.dataset.featureKind === type).length + 1
    card.querySelector("[data-feature-number]").textContent = "（追加番号 " + index + "）"
    // CSVの値をHTMLとして再解釈せず、生成したフォーム属性だけに固有番号を付ける。
    for (const node of fragment.querySelectorAll("[name], [id], [for], [aria-describedby]")) {
      for (const name of ["name", "id", "for", "aria-describedby"]) {
        if (node.hasAttribute(name)) node.setAttribute(name, node.getAttribute(name).replaceAll("FEATURE_INDEX", index))
      }
    }
    for (const row of card.querySelectorAll("[data-feature-field]")) {
      const key = row.dataset.featureField
      const select = row.querySelector("select[name$='[column]']")
      const candidates = [type + "_" + ordinal + "_" + key, type + "_" + key, key]
      const candidate = candidates.find(value => Array.from(select.options).some(option => option.value === value))
      if (candidate) select.value = candidate
    }
    this.listTarget.append(fragment)
    this.element.dispatchEvent(new Event("change", { bubbles: true }))
    this.updateStatus()
    card.querySelector("button").focus()
  }

  remove(event) {
    event.currentTarget.closest(".feature-card").remove()
    this.element.dispatchEvent(new Event("change", { bubbles: true }))
    this.updateStatus()
    this.addTarget.focus()
  }

  updateStatus() {
    this.statusTarget.textContent = this.listTarget.children.length === 0
      ? "追加Featureなし（sourceのみ出力）"
      : this.listTarget.children.length + "件のFeatureを表示順に出力します。"
  }
}
