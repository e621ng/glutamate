# frozen_string_literal: true

require "rails_helper"

# --------------------------------------------------------------------------- #
#                          AutomodRule Scopes                                 #
# --------------------------------------------------------------------------- #

RSpec.describe AutomodRule do
  include_context "as admin"

  # -------------------------------------------------------------------------
  # .enabled
  # -------------------------------------------------------------------------
  describe ".enabled" do
    let!(:enabled_rule)  { create(:automod_rule) }
    let!(:disabled_rule) { create(:disabled_automod_rule) }

    it "includes rules where enabled is true" do
      expect(AutomodRule.enabled).to include(enabled_rule)
    end

    it "excludes rules where enabled is false" do
      expect(AutomodRule.enabled).not_to include(disabled_rule)
    end
  end

  # -------------------------------------------------------------------------
  # .for_* scopes
  # -------------------------------------------------------------------------
  it "keeps the stored bit of every attribute stable" do
    values = AutomodRule::APPLY_TO_ATTRIBUTES.index_with { |name| AutomodRule.flag_value_for(name) }
    expect(values).to eq("comments" => 1, "usernames" => 2, "profile_text" => 4, "blips" => 8, "forum_posts" => 16, "forum_topics" => 32)
  end

  %i[for_blips for_forum_posts for_forum_topics].each do |scope|
    describe ".#{scope}" do
      it "only includes enabled rules with the matching flag" do
        rule = create(:automod_rule, scope)
        create(:disabled_automod_rule, scope)
        create(:automod_rule, :for_comments)
        expect(AutomodRule.public_send(scope)).to contain_exactly(rule)
      end
    end
  end
end
