# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc
]

# 試料メタデータ・連絡先・配列をリクエストログへ残さない。
Rails.application.config.filter_parameters += [:csv_file, :mapping, :submitter, :reference, :feature, :features, :hold_date, :new_species]
