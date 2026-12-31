# frozen_string_literal: true

require "rails_helper"

RSpec.describe AutomodCheckJob do
  include_context "as admin"

  let(:comment) { create(:comment) }

  def perform(*args)
    args = [comment.id] if args.empty?
    described_class.new.perform(*args)
  end

  describe "comment body checks" do
    it "creates a ticket when the comment body matches a for_comments rule" do
      rule = create(:automod_rule, :for_comments, regex: "badword", description: "spam description")
      comment.update_columns(body: "this contains badword")
      expect { perform }.to change(Ticket, :count).by(1)
      ticket = Ticket.last
      expect(ticket.qtype).to eq("comment")
      expect(ticket.disp_id).to eq(comment.id)
      expect(ticket.status).to eq("pending")
      expect(ticket.reason).to include(rule.name)
      expect(ticket.reason).to include(rule.description)
    end

    it "does not create a ticket when the comment body does not match any rule" do
      create(:automod_rule, :for_comments, regex: "badword")
      comment.update_columns(body: "totally clean content")
      expect { perform }.not_to change(Ticket, :count)
    end

    it "does not create a ticket when the only matching rule is not a for_comments rule" do
      create(:automod_rule, :for_usernames, regex: comment.body)
      expect { perform }.not_to change(Ticket, :count)
    end
  end

  describe "blip checks" do
    let(:blip) { create(:blip, body: "this contains badword") }

    it "creates a blip ticket when the body matches a for_blips rule" do
      create(:automod_rule, :for_blips, regex: "badword")
      expect { perform(blip.id, "blip") }.to change(Ticket, :count).by(1)
      expect(Ticket.last).to have_attributes(qtype: "blip", disp_id: blip.id, accused_id: blip.creator_id)
    end

    it "ignores rules for other content" do
      create(:automod_rule, :for_comments, regex: "badword")
      expect { perform(blip.id, "blip") }.not_to change(Ticket, :count)
    end
  end

  describe "forum checks" do
    let(:topic) { create(:forum_topic, title: "a badtitle", original_post_attributes: { body: "this contains badword" }) }
    let(:original_post) { topic.original_post }

    it "creates a forum ticket when the body matches a for_forum_posts rule" do
      create(:automod_rule, :for_forum_posts, regex: "badword")
      expect { perform(original_post.id, "forum_post") }.to change(Ticket, :count).by(1)
      expect(Ticket.last).to have_attributes(qtype: "forum", disp_id: original_post.id, accused_id: original_post.creator_id)
    end

    it "tickets the original post when the topic title matches a for_forum_topics rule" do
      create(:automod_rule, :for_forum_topics, regex: "badtitle")
      create(:forum_post, topic_id: topic.id)
      expect { perform(topic.id, "forum_topic") }.to change(Ticket, :count).by(1)
      expect(Ticket.last).to have_attributes(qtype: "forum", disp_id: original_post.id, accused_id: topic.creator_id)
    end

    it "only checks the title or the body, not both" do
      create(:automod_rule, :for_forum_topics, regex: "badtitle")
      expect { perform(original_post.id, "forum_post") }.not_to change(Ticket, :count)
      AutomodRule.delete_all
      create(:automod_rule, :for_forum_posts, regex: "badword")
      expect { perform(topic.id, "forum_topic") }.not_to change(Ticket, :count)
    end

    it "does not accuse a replier of the title when the original post is gone" do
      create(:automod_rule, :for_forum_topics, regex: "badtitle")
      reply = create(:forum_post, topic_id: topic.id)
      reply.update_columns(creator_id: create(:user).id)
      original_post.destroy!
      expect { perform(topic.id, "forum_topic") }.not_to change(Ticket, :count)
    end

    it "opens a single ticket when both the title and the body match" do
      create(:automod_rule, :for_forum_topics, regex: "badtitle")
      create(:automod_rule, :for_forum_posts, regex: "badword")
      expect do
        perform(original_post.id, "forum_post")
        perform(topic.id, "forum_topic")
      end.to change(Ticket, :count).by(1)
    end
  end

  describe "duplicate ticket prevention" do
    it "does not create a ticket when a pending ticket already exists for the comment" do
      create(:automod_rule, :for_comments, regex: "badword")
      comment.update_columns(body: "this contains badword")
      CurrentUser.as_system do
        Ticket.create!(
          creator_id: User.system.id,
          creator_ip_addr: "127.0.0.1",
          disp_id: comment.id,
          status: "pending",
          qtype: "comment",
          reason: "existing ticket",
        )
      end
      expect { perform }.not_to change(Ticket, :count)
    end

    it "does not create a ticket when a partial ticket already exists for the comment" do
      create(:automod_rule, :for_comments, regex: "badword")
      comment.update_columns(body: "this contains badword")
      CurrentUser.as_system do
        Ticket.create!(
          creator_id: User.system.id,
          creator_ip_addr: "127.0.0.1",
          disp_id: comment.id,
          status: "partial",
          qtype: "comment",
          reason: "existing ticket",
        )
      end
      expect { perform }.not_to change(Ticket, :count)
    end
  end

  describe "disabled rules" do
    it "does not create a ticket when the matching rule is disabled" do
      create(:disabled_automod_rule, :for_comments, regex: "badword")
      comment.update_columns(body: "this contains badword")
      expect { perform }.not_to change(Ticket, :count)
    end
  end

  describe "error handling" do
    it "handles a deleted comment gracefully" do
      comment_id = comment.id
      comment.destroy
      expect { perform(comment_id) }.not_to raise_error
    end
  end
end
