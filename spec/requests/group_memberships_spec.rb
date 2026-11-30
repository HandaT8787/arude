require 'rails_helper'

RSpec.describe "GroupMemberships", type: :request do
  let(:user) { create(:user) }
  let(:group) { create(:group) }
  let!(:owner) { create(:user) }
  let!(:owner_membership) { create(:group_membership, :owner, user: owner, group: group) }
  let!(:admin) { create(:user, :admin) }
  let(:other_group) { create(:group) }
  let(:other_membership) { create(:group_membership, user: user, group: other_group) }

  describe "POST /groups/:group_id/group_memberships" do
    context "ログイン中の一般ユーザーの時" do
      before { sign_in(user) }

      it "グループに参加できる" do
        expect { post group_group_memberships_path(group) }.to change(GroupMembership, :count).by(1)
        expect(response).to redirect_to(group_path(group))
      end

      it "roleはmemberになる" do
        post group_group_memberships_path(group)
        expect(GroupMembership.find_by(user: user, group: group).role).to eq("member")
      end
    end

    context "参加中の一般ユーザーの時" do
      let!(:group_membership) { create(:group_membership, user: user, group: group) }
      before { sign_in(user) }

      it "参加できない" do
        expect { post group_group_memberships_path(group) }.not_to change(GroupMembership, :count)
        expect(response).to redirect_to(group_path(group))
      end
    end

    context "ゲストユーザーの時" do
      let(:guest_user) { create(:user, :guest) }
      before { sign_in(guest_user) }

      it "参加できない" do
        expect { post group_group_memberships_path(group) }.not_to change(GroupMembership, :count)
      end
    end

    context "未ログインの時" do
      it "ログインを求められる（リダイレクトされる）" do
        post group_group_memberships_path(group)
        expect(response).to have_http_status(:redirect)
      end
    end
  end

  describe "DELETE /groups/:group_id/group_memberships/:id" do
    let!(:membership) { create(:group_membership, user: user, group: group) }

    context "本人の時" do
      before { sign_in(user) }

      it "退会できる" do
        expect { delete group_group_membership_path(group, membership) }.to change(GroupMembership, :count).by(-1)
        expect(response).to redirect_to(group_path(group))
      end
    end

    context "他のユーザーの時" do
      let!(:other_user) { create(:user) }
      before { sign_in(other_user) }

      it "退会させられない" do
        expect { delete group_group_membership_path(group, membership) }.not_to change(GroupMembership, :count)
        expect(response).to redirect_to(group_path(group))
      end
    end

    context "オーナー本人の時" do
      before { sign_in(owner) }

      it "オーナーのまま退会できない" do
        expect { delete group_group_membership_path(group, owner_membership) }.not_to change(GroupMembership, :count)
        expect(response).to redirect_to(group_path(group))
        expect(flash[:alert]).to be_present
      end

      it "譲渡して member になれば、退会できる" do
        owner_membership.update!(role: "member")
        expect { delete group_group_membership_path(group, owner_membership) }.to change(GroupMembership, :count).by(-1)
      end
    end

    context "他のメンバーが全員退会済みのオーナーの時" do
      let!(:last_owner) { create(:user) }
      let!(:last_group) { create(:group) }
      let!(:last_membership) { create(:group_membership, :owner, user: last_owner, group: last_group) }

      it "オーナー退会時、他のメンバーが全員退会済みであればグループを削除する" do
        sign_in(last_owner)
        last_post = create(:post, group: last_group, user: last_owner)
        create(:group_membership, user: create(:user, :withdrawn), group: last_group)
        expect { delete group_group_membership_path(last_group, last_membership) }.to change(Group, :count).by(-1)
        expect(last_post.reload.group_id).to be_nil
      end
    end

    context "唯一のメンバーのオーナーの時" do
      let!(:solo_group) { create(:group) }
      let!(:solo_owner) { create(:user) }
      let!(:solo_membership) { create(:group_membership, :owner, user: solo_owner, group: solo_group) }

      it "退会するとグループが削除される" do
        sign_in(solo_owner)
        expect { delete group_group_membership_path(solo_group, solo_membership) }
        .to change(Group, :count).by(-1)
        .and change(GroupMembership, :count).by(-1)
        expect(response).to redirect_to(groups_path)
      end

      it "管理者はそのオーナーの参加を削除できない" do
        sign_in(admin)
        delete group_group_membership_path(solo_group, solo_membership)
        expect(response).to redirect_to(group_path(solo_group))
        expect(flash[:alert]).to be_present
        expect(Group.exists?(solo_group.id)).to be true
        expect(GroupMembership.exists?(solo_membership.id)).to be true
      end
    end

    context "管理者の時" do
      before { sign_in(admin) }

      it "他人を退会させられる" do
        expect { delete group_group_membership_path(group, membership) }.to change(GroupMembership, :count).by(-1)
        expect(response).to redirect_to(group_path(group))
      end

      it "オーナーの参加を削除できない" do
        expect { delete group_group_membership_path(group, owner_membership) }.not_to change(GroupMembership, :count)
      end
    end
  end

  describe "PATCH /groups/:group_id/group_memberships/:id" do
    let!(:new_owner) { create(:user) }
    let!(:new_owner_membership) { create(:group_membership, user: new_owner, group: group) }

    context "現オーナーの時" do
      before { sign_in(owner) }

      it "オーナーを譲渡できる" do
        patch group_group_membership_path(group, new_owner_membership)
        expect(response).to redirect_to(group_path(group))
        expect(new_owner_membership.reload.role).to eq("owner")
        expect(owner_membership.reload.role).to eq("member")
      end

      it "自分自身には譲渡できない" do
        patch group_group_membership_path(group, owner_membership)
        expect(response).to redirect_to(group_path(group))
        expect(owner_membership.reload.role).to eq("owner")
        expect(flash[:alert]).to be_present
      end
    end

    context "オーナーでないメンバーの時" do
      before { sign_in(new_owner) }

      it "譲渡できない" do
        patch group_group_membership_path(group, new_owner_membership)
        expect(response).to redirect_to(group_path(group))
        expect(new_owner_membership.reload.role).to eq("member")
        expect(owner_membership.reload.role).to eq("owner")
      end
    end

    context "管理者の時" do
      before { sign_in(admin) }

      it "現オーナーがいないグループでも、管理者がオーナーを指名できる" do
        patch group_group_membership_path(other_group, other_membership)
        expect(response).to redirect_to(group_path(other_group))
        expect(other_membership.reload.role).to eq("owner")
        expect(other_group.group_memberships.where(role: "owner").count).to eq(1)
      end

      it "現オーナーがいるグループでも、管理者がオーナーを譲渡できる" do
        patch group_group_membership_path(group, new_owner_membership)
        expect(response).to redirect_to(group_path(group))
        expect(new_owner_membership.reload.role).to eq("owner")
        expect(owner_membership.reload.role).to eq("member")
      end
    end
  end
end
