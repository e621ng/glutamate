# frozen_string_literal: true

class AutomodRule < ApplicationRecord
  include Danbooru::HasBitFlags

  # Positions are stored in apply_to: only ever append to this list.
  APPLY_TO_ATTRIBUTES = %w[comments usernames profile_text blips forum_posts forum_topics].freeze
  has_bit_flags APPLY_TO_ATTRIBUTES, field: "apply_to"

  # IDEA: `validate on: :create do errors.add(:creator, :invalid, "must be an admin") unless creator.is_admin?`
  belongs_to_creator

  validates :name, presence: true, uniqueness: { case_sensitive: false }
  validates :regex, presence: true
  validate :validate_regex

  scope :enabled,           -> { where(enabled: true) }
  scope :for_comments,      -> { enabled.where("(apply_to & ?) > 0", flag_value_for("comments")) }
  scope :for_usernames,     -> { enabled.where("(apply_to & ?) > 0", flag_value_for("usernames")) }
  scope :for_profile_text,  -> { enabled.where("(apply_to & ?) > 0", flag_value_for("profile_text")) }
  scope :for_blips,         -> { enabled.where("(apply_to & ?) > 0", flag_value_for("blips")) }
  scope :for_forum_posts,   -> { enabled.where("(apply_to & ?) > 0", flag_value_for("forum_posts")) }
  scope :for_forum_topics,  -> { enabled.where("(apply_to & ?) > 0", flag_value_for("forum_topics")) }

  def match?(text)
    Regexp.new(regex, Regexp::IGNORECASE, timeout: 1.0).match?(text)
  rescue Regexp::TimeoutError
    Rails.logger.warn("AutomodRule ##{id} timed out on a text of #{text.length} characters")
    false
  rescue RegexpError
    false
  end

  private

  def validate_regex
    return if regex.blank?

    compiled = Regexp.new(regex, Regexp::IGNORECASE, timeout: 0.5)
    compiled.match?("#{'a' * 100}\u0000")
  rescue Regexp::TimeoutError
    errors.add(:regex, "causes catastrophic backtracking and cannot be used")
  rescue RegexpError => e
    errors.add(:regex, "is invalid: #{e.message}")
  end
end
