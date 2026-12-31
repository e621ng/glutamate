# frozen_string_literal: true

class AutomodCheckJob < ApplicationJob
  sidekiq_options queue: "default"

  # The default type covers jobs enqueued before other content types were supported.
  def perform(record_id, type = "comment")
    case type
    when "comment"
      record = Comment.find(record_id)
      qtype = "comment"
      rule = find_match(AutomodRule.for_comments, record.body)
    when "blip"
      record = Blip.find(record_id)
      qtype = "blip"
      rule = find_match(AutomodRule.for_blips, record.body)
    when "forum_post"
      record = ForumPost.find(record_id)
      qtype = "forum"
      rule = find_match(AutomodRule.for_forum_posts, record.body)
    when "forum_topic"
      topic = ForumTopic.find(record_id)
      # Topics have no ticket type of their own, so their titles are reported through the original post.
      record = topic.original_post
      # If the real original post was destroyed, this is someone else's reply: don't accuse them.
      return if record&.creator_id != topic.creator_id
      qtype = "forum"
      rule = find_match(AutomodRule.for_forum_topics, topic.title)
    end
    return unless rule

    # Row lock: a topic's title and original post are checked by separate jobs but share a ticket.
    record.with_lock do
      next if Ticket.active.where(qtype: qtype, disp_id: record.id).exists?

      CurrentUser.as_system do
        Ticket.create!(
          creator_id: User.system.id,
          creator_ip_addr: "127.0.0.1",
          disp_id: record.id,
          status: "pending",
          qtype: qtype,
          reason: "AutoMod: #{rule.name} \n#{rule.description}",
        )
      end
    end
  rescue ActiveRecord::RecordNotFound
    # Content was deleted before the job ran; nothing to do.
  end

  private

  def find_match(rules, text)
    rules.find { |rule| rule.match?(text) }
  end
end
