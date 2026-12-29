# <% %> で書けるようにする、フォームのヘルパー
module RbFormHelper
  def rb_labelled_fields_for(*args, &block)
    concat(labelled_fields_for(*args, &block))
  end

  def rb_labelled_form_for(*args, &block)
    concat(labelled_form_for(*args, &block))
  end
end
