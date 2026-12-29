# 画面 (HTML) と、画面が使う JSON エンドポイント。
# JSON 側は URL に .json を付けない: Redmine は format=json を API リクエストとみなし、
# セッション認証を使わないため。
scope '/rb', :as => 'rb' do
  get 'issues/backlog/product/:project_id',      :to => 'rb_queries#show'
  get 'issues/backlog/sprint/:sprint_id',        :to => 'rb_queries#show'

  get 'master_backlog/:project_id',                :to => 'rb_master_backlogs#show'
  get 'master_backlog/:project_id/data',           :to => 'rb_master_backlogs#data'
  get 'master_backlog/:project_id/closed_sprints', :to => 'rb_master_backlogs#closed_sprints'

  post  'sprint/create',                :to => 'rb_sprints#create'
  get   'sprint/:sprint_id',            :to => 'rb_sprints#show'
  match 'sprint/:sprint_id/update',     :to => 'rb_sprints#update', :via => [:post, :put]
  match 'sprint/:sprint_id/close',      :to => 'rb_sprints#close',  :via => [:post, :put]
  put   'sprints/:project_id/close_completed', :to => 'rb_sprints#close_completed'

  get   'story/item/:id',                     :to => 'rb_stories#show'
  get   'story/tooltip/:id',                  :to => 'rb_stories#tooltip'
  get   'story/statuses/:id',                 :to => 'rb_stories#statuses'
  match 'story/create',                       :to => 'rb_stories#create', :via => [:post, :put]
  match 'story/update/:id',                   :to => 'rb_stories#update', :via => [:post, :put]

  get 'calendar/:key/:project_id.ics', :to => 'rb_calendars#ical', :format => 'xml'


  post  'task',     :to => 'rb_tasks#create'
  match 'task/:id', :to => 'rb_tasks#update', :via => [:post, :put]

  get 'taskboards/:sprint_id',           :to => 'rb_taskboards#show'
  get 'taskboards/:sprint_id/data',      :to => 'rb_taskboards#data'
  get 'projects/:project_id/taskboard',  :to => 'rb_taskboards#current'
end
