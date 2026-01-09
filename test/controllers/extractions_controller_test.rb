require "test_helper"

class ExtractionsControllerTest < ActionDispatch::IntegrationTest
  test "should get index" do
    get extractions_index_url
    assert_response :success
  end

  test "should get create" do
    get extractions_create_url
    assert_response :success
  end
end
