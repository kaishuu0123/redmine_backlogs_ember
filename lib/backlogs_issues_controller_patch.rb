# チケットの API (JSON と XML) に、ストーリーポイントとリリースを足す
module BacklogsIssuesControllerPatch
  extend ActiveSupport::Concern

  included do
    after_action :add_backlogs_fields, :only => [:index, :show]
  end

  private

  def add_backlogs_fields
    case params[:format]
    when 'xml' then add_backlogs_fields_to_xml
    when 'json' then add_backlogs_fields_to_json
    end
  end

  def add_backlogs_fields_to_xml
    body = Nokogiri::XML(response.body)
    story_trackers = RbStory.trackers

    body.xpath('//issue').each do |node|
      next unless story_trackers.include?(Integer(node.at('.//tracker')['id']))

      story = RbStory.find(node.at('.//id').text)
      node << body.create_element('story_points', story.story_points.to_s)
      node << body.create_element('release', :id => story.release_id.to_s, :name => story.release.to_s) if story.release
    end

    response.body = body.to_xml
  end

  def add_backlogs_fields_to_json
    callback = (request.params[:callback] || request.params[:jsonp]).to_s.gsub(/[^a-zA-Z0-9_]/, '')
    # JSONP が無効な設定では、callback を指定してもただの JSON が返る
    wrapped = callback.present? && response.body.start_with?("#{callback}(")
    body = JSON.parse(wrapped ? response.body.delete_prefix("#{callback}(").chop : response.body)
    story_trackers = RbStory.trackers

    (body['issues'] || [body['issue']]).each do |issue|
      next unless story_trackers.include?(issue['tracker']['id'])

      story = RbStory.find(issue['id'])
      issue['story_points'] = story.story_points
      issue['release'] = { :release => { :id => story.release_id, :name => story.release.name } } if story.release
    end

    response.body = wrapped ? "#{callback}(#{body.to_json})" : body.to_json
  end
end

IssuesController.include(BacklogsIssuesControllerPatch)
