module Backlogs
  module ActiveRecord
    # position の間隔を空けて並び順を持つリスト。position が小さいほど上に表示する
    module ListWithGaps
      extend ActiveSupport::Concern

      class_methods do
        def acts_as_list_with_gaps(spacing: 50)
          include Items

          define_singleton_method(:list_spacing) { spacing }
          # 対象を絞るクラス (RbStory) は、この scope を上書きする
          scope :backlog_scope, ->(_options = {}) { all }

          before_create :move_to_default_position
        end
      end

      module Items
        attr_writer :higher_item, :lower_item, :rank

        def move_to_default_position
          Backlogs.setting[:new_story_position] == 'bottom' ? move_to_bottom : move_to_top
        end

        def move_to_top
          top = self.class.minimum(:position)
          # position の既定値は 0 なので、新規レコードは値が同じでも採番し直す
          return if !new_record? && position == top && top.present?

          self.position = top.blank? ? 0 : top - self.class.list_spacing
          list_commit
        end

        def move_to_bottom
          bottom = self.class.maximum(:position)
          return if !new_record? && position == bottom && bottom.present?

          self.position = bottom.blank? ? 0 : bottom + self.class.list_spacing
          list_commit
        end

        def first
          self.class.find_by(:position => self.class.minimum(:position))
        end

        def last
          self.class.find_by(:position => self.class.maximum(:position))
        end

        def higher_item
          @higher_item ||= list_prev_next(:prev)
        end

        def lower_item
          @lower_item ||= list_prev_next(:next)
        end

        def list_with_gaps_options
          {}
        end

        def rank
          @rank ||= self.class.backlog_scope(list_with_gaps_options).
            where("#{self.class.table_name}.position <= ?", position).count
        end

        def move_after(reference)
          nxt = reference.send(:lower_item_unscoped)
          return move_to_bottom if nxt.blank?

          if nxt.position - reference.position < 2
            shift_positions('>=', nxt.position, self.class.list_spacing)
            nxt.position += self.class.list_spacing
          end
          self.position = (nxt.position + reference.position) / 2
          list_commit
        end

        def move_before(reference)
          prev = reference.send(:higher_item_unscoped)
          return move_to_top if prev.blank?

          if reference.position - prev.position < 2
            shift_positions('<=', prev.position, -self.class.list_spacing)
            prev.position -= self.class.list_spacing
          end
          self.position = (reference.position + prev.position) / 2
          list_commit
        end

        private

        def higher_item_unscoped
          @higher_item_unscoped ||= list_prev_next(:prev, false)
        end

        def lower_item_unscoped
          @lower_item_unscoped ||= list_prev_next(:next, false)
        end

        # 間に入れる余地がないときに、片側をまとめてずらす
        def shift_positions(operator, from, amount)
          self.class.unscoped.where("position #{operator} ?", from).update_all(['position = position + ?', amount])
        end

        # updated_on や lock_version を変えずに position だけを保存する (ハッシュで渡すと lock_version が増える)
        def list_commit
          return if position.nil? || new_record?

          self.class.unscoped.where(:id => id).update_all(['position = ?', position])
        end

        def list_prev_next(direction, scoped = true)
          return nil if new_record?
          raise "#{self.class}##{id}: cannot request #{direction} for nil position" unless position

          column = "#{self.class.table_name}.position"
          list = scoped ? self.class.backlog_scope(list_with_gaps_options) : self.class
          if direction == :prev
            list.where("#{column} < ?", position).order("#{column} desc").first
          else
            list.where("#{column} > ?", position).order("#{column} asc").first
          end
        end
      end
    end
  end
end

ActiveRecord::Base.include(Backlogs::ActiveRecord::ListWithGaps)
