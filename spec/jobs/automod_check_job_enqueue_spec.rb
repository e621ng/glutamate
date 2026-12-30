# frozen_string_literal: true

require "rails_helper"

# --------------------------------------------------------------------------- #
#                 AutomodCheckJob enqueueing by checked content               #
# --------------------------------------------------------------------------- #

RSpec.describe AutomodCheckJob do
  include_context "as admin"

  before { described_class.clear }

  def enqueued
    described_class.jobs.pluck("args")
  end

  describe "blips" do
    it "enqueues on create" do
      blip = create(:blip)
      expect(enqueued).to eq([[blip.id, "blip"]])
    end

    it "enqueues on body changes only" do
      blip = create(:blip)
      described_class.clear
      blip.delete!
      expect(enqueued).to be_empty
      blip.update!(body: "a changed body")
      expect(enqueued).to eq([[blip.id, "blip"]])
    end
  end

  describe "forum posts and topics" do
    let!(:topic) { create(:forum_topic) }
    let(:post) { topic.original_post }

    it "enqueues the title and the original post of a new topic" do
      expect(enqueued).to contain_exactly([topic.id, "forum_topic"], [post.id, "forum_post"])
    end

    it "enqueues on post body changes only" do
      reply = create(:forum_post, topic_id: topic.id)
      described_class.clear
      reply.hide!
      expect(enqueued).to be_empty
      reply.update!(body: "a changed body")
      expect(enqueued).to eq([[reply.id, "forum_post"]])
    end

    it "enqueues on topic title changes only" do
      described_class.clear
      topic.update!(is_sticky: true)
      expect(enqueued).to be_empty
      topic.update!(title: "a changed title")
      expect(enqueued).to eq([[topic.id, "forum_topic"]])
    end

    it "ignores replies and edits made by ForumUpdater" do
      described_class.clear
      updater = ForumUpdater.new(topic, forum_post: post, expected_title: topic.title)
      expect { updater.update("approved", "APPROVED") }.to change { topic.posts.count }.by(1)
      expect(topic.reload.title).to start_with("[APPROVED]")
      expect(post.reload.body).to include("EDIT: approved")
      expect(enqueued).to be_empty
    end
  end
end
