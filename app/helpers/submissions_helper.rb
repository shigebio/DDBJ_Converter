module SubmissionsHelper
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
