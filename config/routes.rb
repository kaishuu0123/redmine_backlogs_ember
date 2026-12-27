# 画面 (HTML) と、画面が使う JSON エンドポイント。
# JSON 側は URL に .json を付けない: Redmine は format=json を API リクエストとみなし、
# セッション認証を使わないため。
scope '/rb', :as => 'rb' do
  get    'releases/:project_id',          :to => 'rb_releases#index'
  match  'release/:project_id/new',       :to => 'rb_releases#new',    :via => :get
  post   'release/:project_id/new',       :to => 'rb_releases#create'
  get    'release/:release_id',           :to => 'rb_releases#show'
  delete 'release/:release_id',           :to => 'rb_releases#destroy'
  match  'release/:release_id/edit',      :to => 'rb_releases#edit',   :via => [:get, :post]
  put    'release/:release_id/update',    :to => 'rb_releases#update'

  match  'releases_multiview/:project_id/new',             :to => 'rb_releases_multiview#new',     :via => [:get, :post]
  get    'releases_multiview/:release_multiview_id',       :to => 'rb_releases_multiview#show'
  delete 'releases_multiview/:release_multiview_id',       :to => 'rb_releases_multiview#destroy'
  match  'releases_multiview/:release_multiview_id/edit',  :to => 'rb_releases_multiview#edit',    :via => [:get, :post]

  get 'wikis/:sprint_id',                        :to => 'rb_wikis#show'
  get 'wikis/:sprint_id/edit',                   :to => 'rb_wikis#edit'
  get 'issues/backlog/product/:project_id',      :to => 'rb_queries#show'
  get 'issues/backlog/sprint/:sprint_id',        :to => 'rb_queries#show'
  get 'issues/impediments/sprint/:sprint_id',    :to => 'rb_queries#impediments'
  get 'statistics',                              :to => 'rb_all_projects#statistics'

  get 'master_backlog/:project_id',                :to => 'rb_master_backlogs#show'
  get 'master_backlog/:project_id/data',           :to => 'rb_master_backlogs#data'
  get 'master_backlog/:project_id/closed_sprints', :to => 'rb_master_backlogs#closed_sprints'

  post  'impediment/create',       :to => 'rb_impediments#create'
  match 'impediment/update/:id',   :to => 'rb_impediments#update', :via => [:post, :put]

  post  'sprint/create',                :to => 'rb_sprints#create'
  match 'sprint/:sprint_id/update',     :to => 'rb_sprints#update', :via => [:post, :put]
  match 'sprint/:sprint_id/close',      :to => 'rb_sprints#close',  :via => [:post, :put]
  match 'sprint/:sprint_id/reset',      :to => 'rb_sprints#reset',  :via => [:post, :put]
  put   'sprints/:project_id/close_completed', :to => 'rb_sprints#close_completed'

  get   'stories/:project_id/:sprint_id.pdf', :to => 'rb_stories#index', :format => 'pdf'
  get   'stories/:project_id.pdf',            :to => 'rb_stories#index', :format => 'pdf'
  get   'story/tooltip/:id',                  :to => 'rb_stories#tooltip'
  match 'story/create',                       :to => 'rb_stories#create', :via => [:post, :put]
  match 'story/update/:id',                   :to => 'rb_stories#update', :via => [:post, :put]

  get 'calendar/:key/:project_id.ics', :to => 'rb_calendars#ical', :format => 'xml'

  match 'project/:project_id/backlogs', :to => 'rb_project_settings#project_settings', :via => [:get, :post]

  post  'task',     :to => 'rb_tasks#create'
  match 'task/:id', :to => 'rb_tasks#update', :via => [:post, :put]

  get 'taskboards/:sprint_id',           :to => 'rb_taskboards#show'
  get 'taskboards/:sprint_id/data',      :to => 'rb_taskboards#data'
  get 'projects/:project_id/taskboard',  :to => 'rb_taskboards#current'
end
