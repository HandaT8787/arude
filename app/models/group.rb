class Group < ApplicationRecord
  # グループを削除すると参加の記録（メンバーシップ）も消える
  has_many :group_memberships, dependent: :destroy
  has_many :users, through: :group_memberships

  # グループを削除するとグループ投稿のグループIDが空になり、全体投稿に変わる
  has_many :posts, dependent: :nullify

  validates :name, presence: true, uniqueness: true

  # 退会していないオーナーを返す。退会済みなら管理者が次のオーナーを指定するためnilを返す
  def owner
    group_memberships.joins(:user).find_by(role: "owner", users: { status: "active" })&.user
  end

  # 退会済みのメンバーは数えない
  # 残りが退会済みのメンバーだけのグループでオーナーが退会できなくなるのを防ぐため
  def solo_member?
    group_memberships.joins(:user).where(users: { status: "active" }).count == 1
  end
end
