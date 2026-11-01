module SubmissionsHelper
  def form_value(*keys, default: nil)
    value = (@form_state || {}).dig(*keys.map(&:to_s))
    value.nil? ? default : value
  end

  def organelle_options(value)
    options = [['出力しない（核ゲノムなど）', '']] + DdbjMss::ValidationRules::ORGANELLES.map { |v| [v, v] }
    # 保存済みの不正値も保持して、利用者が確認して直せるようにする。
    options << ["要修正: #{value}", value] if value.present? && !DdbjMss::ValidationRules::ORGANELLES.include?(value)
    options
  end

  def input_hint(key)
    DdbjMss::Guidance.fetch(key)
  end

  # ホバー時は入力欄のtitle、キーボード・タッチでは開閉可能な説明を使用する。
  def input_help(key, id: key)
    tag.details(class: 'input-help', id: "hint_#{id}") do
      safe_join([tag.summary('入力例・注意点'), tag.p(input_hint(key))])
    end
  end
end
