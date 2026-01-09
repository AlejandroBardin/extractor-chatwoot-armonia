class AddChatwootLinkToConversations < ActiveRecord::Migration[8.1]
  def change
    add_column :conversations, :chatwoot_link, :string
  end
end
