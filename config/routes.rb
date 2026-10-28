Rails.application.routes.draw do
  root 'submissions#new'
  resources :submissions, only: [:create]
  get '/submissions/current', to: 'submissions#show', as: :current_submission
  post '/submissions/export', to: 'submissions#export', as: :export_submissions
  get '/submissions/download/:filename', to: 'submissions#download', as: :download_submission,
      constraints: { filename: /(?:annotation\.ann|sequences\.fasta|manifest\.tsv)/ }
end
