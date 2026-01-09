class AddChatwootUrlToConversations < ActiveRecord::Migration[8.1]
  def change
    add_column :conversations, :chatwoot_url, :string
    add_index :conversations, :chatwoot_url
  end
end
