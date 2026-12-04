# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_04_000001) do
  create_table "access_conditions", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.string "name"
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "active_admin_comments", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "author_id"
    t.string "author_type"
    t.text "body", size: :medium
    t.datetime "created_at", precision: nil, null: false
    t.string "namespace"
    t.integer "resource_id", null: false
    t.string "resource_type", null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["author_type", "author_id"], name: "index_active_admin_comments_on_author_type_and_author_id"
    t.index ["namespace"], name: "index_active_admin_comments_on_namespace"
    t.index ["resource_type", "resource_id"], name: "index_admin_notes_on_resource_type_and_resource_id"
  end

  create_table "admin_messages", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.datetime "finish_at", precision: nil, null: false
    t.text "message", size: :medium, null: false
    t.datetime "start_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "agent_roles", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
  end

  create_table "collection_countries", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "collection_id"
    t.integer "country_id"
    t.index ["collection_id", "country_id"], name: "index_collection_countries_on_collection_id_and_country_id", unique: true
  end

  create_table "collection_languages", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "collection_id"
    t.integer "language_id"
    t.index ["collection_id", "language_id"], name: "index_collection_languages_on_collection_id_and_language_id", unique: true
    t.index ["language_id"], name: "index_collection_languages_on_language_id"
  end

  create_table "collections", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "access_condition_id"
    t.text "access_narrative", size: :medium
    t.integer "collector_id", null: false
    t.text "comments", size: :medium
    t.boolean "complete"
    t.datetime "created_at", precision: nil, null: false
    t.boolean "deposit_form_received"
    t.text "description", size: :medium, null: false
    t.string "doi"
    t.float "east_limit"
    t.integer "field_of_research_id"
    t.boolean "has_deposit_form"
    t.string "identifier", null: false, collation: "utf8mb4_bin"
    t.text "media"
    t.string "metadata_source"
    t.float "north_limit"
    t.integer "operator_id"
    t.string "orthographic_notes"
    t.boolean "private"
    t.string "region"
    t.float "south_limit"
    t.string "tape_location"
    t.string "title", null: false
    t.integer "university_id"
    t.datetime "updated_at", precision: nil, null: false
    t.float "west_limit"
    t.index ["access_condition_id"], name: "index_collections_on_access_condition_id"
    t.index ["collector_id"], name: "index_collections_on_collector_id"
    t.index ["created_at"], name: "index_collections_on_created_at"
    t.index ["field_of_research_id"], name: "index_collections_on_field_of_research_id"
    t.index ["identifier"], name: "index_collections_on_identifier", unique: true
    t.index ["operator_id"], name: "index_collections_on_operator_id"
    t.index ["private"], name: "index_collections_on_private"
    t.index ["university_id"], name: "index_collections_on_university_id"
    t.index ["updated_at"], name: "index_collections_on_updated_at"
  end

  create_table "collections_funding_bodies", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "collection_id", null: false
    t.integer "funding_body_id", null: false
    t.index ["collection_id", "funding_body_id"], name: "lookup_by_collection_and_funding_body_index"
  end

  create_table "comments", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.text "body", size: :medium, null: false
    t.integer "commentable_id", null: false
    t.string "commentable_type", null: false
    t.datetime "created_at", precision: nil, null: false
    t.integer "owner_id", null: false
    t.string "status"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["commentable_id", "commentable_type"], name: "index_comments_on_commentable_id_and_commentable_type"
    t.index ["owner_id"], name: "index_comments_on_owner_id"
  end

  create_table "countries", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "code"
    t.string "name"
    t.index ["code"], name: "index_countries_on_code", unique: true
    t.index ["name"], name: "index_countries_on_name", unique: true
  end

  create_table "countries_languages", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "country_id", null: false
    t.integer "language_id", null: false
    t.index ["country_id", "language_id"], name: "index_countries_languages_on_country_id_and_language_id", unique: true
    t.index ["language_id"], name: "index_countries_languages_on_language_id"
  end

  create_table "data_categories", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name"
    t.index ["name"], name: "index_data_categories_on_name", unique: true
  end

  create_table "data_types", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
  end

  create_table "discourse_types", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.index ["name"], name: "index_discourse_types_on_name", unique: true
  end

  create_table "downloads", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.integer "essence_id"
    t.datetime "updated_at", precision: nil, null: false
    t.integer "user_id"
    t.index ["essence_id"], name: "index_downloads_on_essence_id"
    t.index ["user_id"], name: "index_downloads_on_user_id"
  end

  create_table "dump_for_nick", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "collid", null: false
    t.text "content_languages", size: :long
    t.string "itemid", null: false
    t.text "subject_languages", size: :long
  end

  create_table "entities", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "entity_id", null: false
    t.string "entity_type", null: false
    t.integer "essences_count", default: 0, null: false
    t.string "identifier", null: false
    t.string "identifier_sort"
    t.integer "items_count", default: 0, null: false
    t.string "media_types", limit: 1000
    t.string "member_of"
    t.date "originated_on"
    t.boolean "private", default: false, null: false
    t.string "title"
    t.datetime "updated_at", null: false
    t.index ["entity_type", "entity_id"], name: "index_entities_on_entity_type_and_entity_id", unique: true
    t.index ["entity_type", "member_of"], name: "index_entities_on_entity_type_and_member_of"
    t.index ["identifier"], name: "index_entities_on_identifier"
    t.index ["identifier_sort"], name: "index_entities_on_identifier_sort"
    t.index ["member_of"], name: "index_entities_on_member_of"
  end

  create_table "essence_annotations", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "annotation_essence_id", null: false
    t.datetime "created_at", null: false
    t.integer "target_essence_id", null: false
    t.datetime "updated_at", null: false
    t.index ["annotation_essence_id", "target_essence_id"], name: "index_essence_annotations_unique_pair", unique: true
    t.index ["annotation_essence_id"], name: "index_essence_annotations_on_annotation_essence_id"
    t.index ["target_essence_id"], name: "index_essence_annotations_on_target_essence_id"
  end

  create_table "essences", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "bitrate"
    t.integer "channels"
    t.datetime "created_at", precision: nil
    t.bigint "created_by_id"
    t.boolean "derived_files_generated", default: false
    t.string "doi"
    t.float "duration"
    t.text "extracted_content", size: :long
    t.string "extracted_content_type"
    t.string "filename"
    t.integer "fps"
    t.text "ingest_notes", size: :long
    t.integer "item_id"
    t.string "mimetype"
    t.integer "samplerate"
    t.bigint "size"
    t.datetime "updated_at", precision: nil
    t.index ["created_at"], name: "index_essences_on_created_at"
    t.index ["created_by_id"], name: "index_essences_on_created_by_id"
    t.index ["item_id", "filename"], name: "index_essences_on_item_id_and_filename", unique: true
    t.index ["item_id"], name: "index_essences_on_item_id"
    t.index ["updated_at"], name: "index_essences_on_updated_at"
  end

  create_table "fields_of_research", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "identifier"
    t.string "name"
    t.index ["identifier"], name: "index_fields_of_research_on_identifier", unique: true
    t.index ["name"], name: "index_fields_of_research_on_name", unique: true
  end

  create_table "fields_of_research_backup", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "id", default: 0, null: false
    t.string "identifier"
    t.string "name"
  end

  create_table "funding_bodies", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.string "key_prefix"
    t.string "name", null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "grants", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "collection_id"
    t.integer "funding_body_id"
    t.string "grant_identifier"
    t.index ["collection_id", "funding_body_id"], name: "index_grants_on_collection_id_and_funding_body_id"
    t.index ["collection_id"], name: "index_grants_on_collection_id"
    t.index ["funding_body_id"], name: "index_grants_on_funding_body_id"
  end

  create_table "item_agents", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "agent_role_id", null: false
    t.integer "item_id", null: false
    t.integer "user_id", null: false
    t.index ["item_id", "user_id", "agent_role_id"], name: "index_item_agents_on_item_id_and_user_id_and_agent_role_id", unique: true
  end

  create_table "item_content_languages", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "item_id", null: false
    t.integer "language_id", null: false
    t.index ["item_id", "language_id"], name: "index_item_content_languages_on_item_id_and_language_id", unique: true
    t.index ["language_id"], name: "index_item_content_languages_on_language_id"
  end

  create_table "item_countries", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "country_id", null: false
    t.integer "item_id", null: false
    t.index ["item_id", "country_id"], name: "index_item_countries_on_item_id_and_country_id", unique: true
  end

  create_table "item_data_categories", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "data_category_id", null: false
    t.integer "item_id", null: false
    t.index ["item_id", "data_category_id"], name: "index_item_data_categories_on_item_id_and_data_category_id", unique: true
  end

  create_table "item_data_types", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "data_type_id", null: false
    t.integer "item_id", null: false
    t.index ["data_type_id"], name: "index_item_data_types_on_data_type_id"
    t.index ["item_id"], name: "index_item_data_types_on_item_id"
  end

  create_table "item_subject_languages", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "item_id", null: false
    t.integer "language_id", null: false
    t.index ["item_id", "language_id"], name: "index_item_subject_languages_on_item_id_and_language_id", unique: true
    t.index ["language_id"], name: "index_item_subject_languages_on_language_id"
  end

  create_table "items", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "access_condition_id"
    t.text "access_narrative", size: :medium
    t.text "admin_comment", size: :medium
    t.boolean "born_digital"
    t.integer "collection_id", null: false
    t.integer "collector_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.text "description", size: :medium, null: false
    t.string "dialect"
    t.datetime "digitised_on", precision: nil
    t.integer "discourse_type_id"
    t.string "doi"
    t.float "east_limit"
    t.integer "essences_count"
    t.boolean "external", default: false
    t.string "identifier", null: false, collation: "utf8mb4_bin"
    t.text "ingest_notes", size: :medium
    t.string "language"
    t.boolean "metadata_exportable", default: false, null: false
    t.datetime "metadata_exported_on", precision: nil
    t.datetime "metadata_imported_on", precision: nil
    t.float "north_limit"
    t.integer "operator_id"
    t.text "original_media", size: :medium
    t.date "originated_on"
    t.text "originated_on_narrative", size: :medium
    t.boolean "private"
    t.datetime "received_on", precision: nil
    t.string "region"
    t.float "south_limit"
    t.boolean "tapes_returned"
    t.string "title", null: false
    t.text "tracking", size: :medium
    t.integer "university_id"
    t.datetime "updated_at", precision: nil, null: false
    t.string "url"
    t.float "west_limit"
    t.index ["access_condition_id"], name: "index_items_on_access_condition_id"
    t.index ["collection_id", "private", "updated_at"], name: "index_items_on_collection_id_and_private_and_updated_at"
    t.index ["collection_id"], name: "index_items_on_collection_id"
    t.index ["collector_id"], name: "index_items_on_collector_id"
    t.index ["created_at"], name: "index_items_on_created_at"
    t.index ["discourse_type_id"], name: "index_items_on_discourse_type_id"
    t.index ["identifier", "collection_id"], name: "index_items_on_identifier_and_collection_id", unique: true
    t.index ["operator_id"], name: "index_items_on_operator_id"
    t.index ["university_id"], name: "index_items_on_university_id"
    t.index ["updated_at"], name: "index_items_on_updated_at"
  end

  create_table "language_equivalents", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.json "evidence", null: false
    t.integer "language_id", null: false
    t.integer "related_language_id", null: false
    t.index ["language_id", "related_language_id"], name: "index_language_equivalents_on_pair", unique: true
    t.index ["related_language_id"], name: "index_language_equivalents_on_related_language_id"
    t.check_constraint "`language_id` < `related_language_id`", name: "language_equivalents_ordered"
  end

  create_table "language_refresh_runs", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "finished_at"
    t.text "report", size: :medium
    t.json "sources"
    t.datetime "started_at"
    t.string "status", default: "running", null: false
    t.datetime "updated_at", null: false
  end

  create_table "languages", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "code"
    t.boolean "dialect", default: false, null: false
    t.float "east_limit"
    t.string "name"
    t.float "north_limit"
    t.boolean "retired", default: false, null: false
    t.string "source", null: false
    t.float "south_limit"
    t.float "west_limit"
    t.index ["code", "source"], name: "index_languages_on_code_and_source", unique: true
  end

  create_table "latlon_boundaries", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "country_id", null: false
    t.decimal "east_limit", precision: 6, scale: 3, null: false
    t.decimal "north_limit", precision: 6, scale: 3, null: false
    t.decimal "south_limit", precision: 6, scale: 3, null: false
    t.decimal "west_limit", precision: 6, scale: 3, null: false
    t.boolean "wrapped", default: false
    t.index ["country_id"], name: "index_latlon_boundaries_on_country_id"
  end

  create_table "oauth_access_grants", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "application_id", null: false
    t.string "code_challenge"
    t.string "code_challenge_method"
    t.datetime "created_at", null: false
    t.integer "expires_in", null: false
    t.text "redirect_uri", null: false
    t.bigint "resource_owner_id", null: false
    t.datetime "revoked_at"
    t.string "scopes", default: "", null: false
    t.string "token", null: false
    t.index ["application_id"], name: "index_oauth_access_grants_on_application_id"
    t.index ["resource_owner_id"], name: "index_oauth_access_grants_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_grants_on_token", unique: true
  end

  create_table "oauth_access_tokens", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "application_id", null: false
    t.datetime "created_at", null: false
    t.integer "expires_in"
    t.string "previous_refresh_token", default: "", null: false
    t.string "refresh_token"
    t.bigint "resource_owner_id"
    t.datetime "revoked_at"
    t.string "scopes"
    t.string "token", null: false
    t.index ["application_id"], name: "index_oauth_access_tokens_on_application_id"
    t.index ["refresh_token"], name: "index_oauth_access_tokens_on_refresh_token", unique: true
    t.index ["resource_owner_id"], name: "index_oauth_access_tokens_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_tokens_on_token", unique: true
  end

  create_table "oauth_applications", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.boolean "admin_only", default: false, null: false
    t.boolean "confidential", default: true, null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.string "secret", null: false
    t.string "uid", null: false
    t.datetime "updated_at", null: false
    t.index ["uid"], name: "index_oauth_applications_on_uid", unique: true
  end

  create_table "oauth_openid_requests", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "access_grant_id", null: false
    t.string "nonce", null: false
    t.index ["access_grant_id"], name: "index_oauth_openid_requests_on_access_grant_id"
  end

  create_table "permissions", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "grantable_id", null: false
    t.string "grantable_type", null: false
    t.string "level", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["grantable_type", "grantable_id", "user_id", "level"], name: "index_permissions_on_grantable_and_user_and_level", unique: true
    t.index ["user_id"], name: "index_permissions_on_user_id"
  end

  create_table "searchjoy_conversions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "convertable_id"
    t.string "convertable_type"
    t.datetime "created_at"
    t.bigint "search_id"
    t.index ["convertable_type", "convertable_id"], name: "index_searchjoy_conversions_on_convertable"
    t.index ["search_id"], name: "index_searchjoy_conversions_on_search_id"
  end

  create_table "searchjoy_searches", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "converted_at"
    t.datetime "created_at"
    t.string "normalized_query"
    t.string "query"
    t.integer "results_count"
    t.string "search_family"
    t.string "search_type"
    t.bigint "user_id"
    t.index ["created_at"], name: "index_searchjoy_searches_on_created_at"
    t.index ["search_type", "created_at"], name: "index_searchjoy_searches_on_search_type_and_created_at"
    t.index ["search_type", "normalized_query", "created_at"], name: "index_searchjoy_searches_on_search_type_query"
    t.index ["user_id"], name: "index_searchjoy_searches_on_user_id"
  end

  create_table "universities", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.string "name"
    t.string "party_identifier"
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "users", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "address"
    t.string "address2"
    t.boolean "admin", default: false, null: false
    t.boolean "collector", default: false, null: false
    t.datetime "confirmation_sent_at", precision: nil
    t.string "confirmation_token"
    t.datetime "confirmed_at", precision: nil
    t.boolean "contact_only", default: false
    t.string "country"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.string "current_sign_in_ip"
    t.string "email"
    t.string "encrypted_password", default: "", null: false
    t.integer "failed_attempts", default: 0
    t.string "first_name", null: false
    t.string "last_name"
    t.datetime "last_sign_in_at", precision: nil
    t.string "last_sign_in_ip"
    t.datetime "locked_at", precision: nil
    t.string "party_identifier"
    t.string "phone"
    t.datetime "remember_created_at", precision: nil
    t.datetime "reset_password_sent_at", precision: nil
    t.string "reset_password_token"
    t.string "rights_transfer_reason"
    t.integer "rights_transferred_to_id"
    t.integer "sign_in_count", default: 0
    t.datetime "terms_accepted_at"
    t.string "unconfirmed_email"
    t.string "unikey"
    t.string "unlock_token"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["first_name", "last_name"], name: "index_users_on_first_name_and_last_name"
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["rights_transferred_to_id"], name: "index_users_on_rights_transferred_to_id"
    t.index ["unikey"], name: "index_users_on_unikey", unique: true
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
  end

  create_table "versions", id: :integer, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: nil
    t.string "event", null: false
    t.integer "item_id", null: false
    t.string "item_type", null: false
    t.text "object", size: :long
    t.text "object_changes", size: :long
    t.string "whodunnit"
    t.index ["item_type", "item_id"], name: "index_versions_on_item_type_and_item_id"
  end

  add_foreign_key "collection_languages", "languages"
  add_foreign_key "countries_languages", "languages"
  add_foreign_key "essence_annotations", "essences", column: "annotation_essence_id", on_delete: :cascade
  add_foreign_key "essence_annotations", "essences", column: "target_essence_id", on_delete: :cascade
  add_foreign_key "essences", "users", column: "created_by_id"
  add_foreign_key "item_agents", "items", on_delete: :cascade
  add_foreign_key "item_content_languages", "items", on_delete: :cascade
  add_foreign_key "item_content_languages", "languages"
  add_foreign_key "item_countries", "items", on_delete: :cascade
  add_foreign_key "item_data_categories", "items", on_delete: :cascade
  add_foreign_key "item_data_types", "items", on_delete: :cascade
  add_foreign_key "item_subject_languages", "items", on_delete: :cascade
  add_foreign_key "item_subject_languages", "languages"
  add_foreign_key "language_equivalents", "languages"
  add_foreign_key "language_equivalents", "languages", column: "related_language_id"
  add_foreign_key "oauth_access_grants", "oauth_applications", column: "application_id"
  add_foreign_key "oauth_access_grants", "users", column: "resource_owner_id"
  add_foreign_key "oauth_access_tokens", "oauth_applications", column: "application_id"
  add_foreign_key "oauth_access_tokens", "users", column: "resource_owner_id"
  add_foreign_key "oauth_openid_requests", "oauth_access_grants", column: "access_grant_id", on_delete: :cascade
  add_foreign_key "permissions", "users", on_delete: :cascade
end
