# Authorisation policy for Nabu — the single source of truth for "who can do what".
#
# CORE PRINCIPLE: attribution is not access.
#   The `collector` and `operator` fields (on collections and items) and item agents are
#   pure historical metadata — they record *who did the work* and confer NO rights. All
#   access comes from explicit, admin-assigned grants. Nothing here keys off collector_id
#   or operator_id; if you find yourself adding such a rule, stop — that was Phase 1's bug.
#
# ACCESS TIERS (each tier is a superset of the one above):
#
#   Tier      | View private | Download incl. closed | Edit | Preservation masters
#   --------- | ------------ | --------------------- | ---- | --------------------
#   Read-only | yes          | yes                   | no   | no
#   Edit      | yes          | yes                   | yes  | no
#   Admin     | yes          | yes                   | yes  | yes
#
# Each non-admin tier is backed by a row in the single polymorphic `permissions` table
# (user_id + the polymorphic `grantable` record + a `level` of read or edit):
#
#   Tier      | Grantable  | level
#   --------- | ---------- | -----
#   Read-only | Collection | read
#   Edit      | Collection | edit
#   Read-only | Item       | read
#   Edit      | Item       | edit
#
#   A collection-level read grant CASCADES to every item in the collection and its essences —
#   see the `collection: { collection_permissions: { level: 'read' } }` rules below. Admin is
#   the `admin` boolean on User and short-circuits everything via `can :manage, :all`.
#   Grants are read through polymorphic associations that inject the correct `grantable_type`;
#   the explicit `level:` keeps read and edit genuinely distinguished. Collection and Item name
#   these associations differently (`collection_permissions` vs `item_permissions`) so that
#   accessible_by, when one rule traverses both levels, generates distinct join aliases rather
#   than colliding on a single `permissions` name.
#
# CROSS-CUTTING RULES — enforced elsewhere, noted here so the whole policy reads in one place:
#   * Preservation masters (.mxf/.mkv, Essence#is_archived?) are admin-only. NOT enforced
#     here — see EssencesController#download/#display and Api::V1::OniController, which
#     reject non-admins regardless of any grant below.
#   * Contacts (contact_only users) can never hold a grant. Enforced by the
#     RejectsContactGrants concern on the Permission model, not here.
#   * Grant assignment is admin-only — the grant fields are admin-gated in the collection
#     and item controllers/forms, so a non-admin's save never adds or removes a grant.
#   * The `private` flag is admin-only — `:private` is admin-gated in the collection and item
#     controllers/forms, so a non-admin's save never changes visibility in either direction.
#     Non-admins still see the current state as a disabled checkbox. Note VersionsController#revert
#     reifies whole records and so can still restore a previous `private` value.
#
# SEARCH VISIBILITY: the :read rules here are the canonical policy; the search indexes
#   mirror them via a single denormalised access_user_ids union per document (see the Item note
#   below and spec/requests/search_authorisation_consistency_spec.rb). Change a read path here and
#   you must update the access_user_ids union in search_data and that spec.
# rubocop:disable Metrics/AbcSize,Metrics/MethodLength
class Ability
  include CanCan::Ability

  def initialize(user)
    #############
    # Guests
    #############

    if user.nil?
      can :read, Collection, private: false
      can %i[read data], Item, { private: false, collection: { private: false } }
      can :read, Entity, private: false

      return
    end

    #############
    # PARADISEC admins
    #############
    if user.admin?
      can :manage, :all

      return
    end

    #############
    # Users
    #############

    # Users can manage themselves
    can :manage, User, id: user.id
    can :read, User

    #############
    # Meta data models
    #############

    # Anyone can create a university
    # FIXME: normal users shouldn't be able to create universities
    can :create, University

    # Anyone can read these entities - need them for creation
    can :read, Language
    can :read, Country
    can :read, DataCategory
    # DataType seems to work fine without this `can` statement, but include it for consistency.
    can :read, DataType
    can :read, DiscourseType


    #############
    # Entities
    #############

    # Public entities can be read by anyone
    can :read, Entity, private: false

    #############
    # Collections
    #############

    # Anyone can view non-private collections
    can :read, Collection, private: false
    can :read, Entity, entity_type: 'Collection', collection: { private: false }

    # Members of any item in a collection can read the collection
    can :read, Collection, items: { item_permissions: { user_id: user.id, level: 'read' } }
    can :read, Entity, entity_type: 'Collection', collection: { items: { item_permissions: { user_id: user.id, level: 'read' } } }
    can :read, Collection, items: { item_permissions: { user_id: user.id, level: 'edit' } }
    can :read, Entity, entity_type: 'Collection', collection: { items: { item_permissions: { user_id: user.id, level: 'edit' } } }
    can %i[read update], Collection, collection_permissions: { user_id: user.id, level: 'edit' }
    can :read, Entity, entity_type: 'Collection', collection: { collection_permissions: { user_id: user.id, level: 'edit' } }

    # read-level permissions are read-only grantees of the whole collection
    can :read, Collection, collection_permissions: { user_id: user.id, level: 'read' }
    can :read, Entity, entity_type: 'Collection', collection: { collection_permissions: { user_id: user.id, level: 'read' } }

    # Only admins can create a collection
    cannot :create, Collection

    can :public_ro_crate, Collection, collection_permissions: { user_id: user.id }

    can :advanced_search, Collection
    cannot :search_csv, Collection
    cannot :bulk_edit, Collection
    cannot :bulk_update, Collection


    #############
    # Items
    #############

    # NOTE: these Item :read grants are the canonical visibility policy. The search indexes
    # mirror them via a single denormalised access_user_ids union (Item.search_user_fields ->
    # access_user_ids = item editors + read-grantees + collection editors + read-grantees)
    # consumed by HasSearch#visibility_clauses. If you add or remove a read path here, update the
    # access_user_ids union in search_data and spec/requests/search_authorisation_consistency_spec.rb,
    # which pins the two together.
    can %i[read data], Item, { private: false, collection: { private: false } }
    can :read, Entity, entity_type: 'Item', item: { private: false, collection: { private: false } }

    can %i[read data], Item, item_permissions: { user_id: user.id, level: 'read' }
    can :read, Entity, entity_type: 'Item', item: { item_permissions: { user_id: user.id, level: 'read' } }
    can %i[read data], Item, item_permissions: { user_id: user.id, level: 'edit' }
    can :read, Entity, entity_type: 'Item', item: { item_permissions: { user_id: user.id, level: 'edit' } }

    # The collection cascade: both the Item rule and the Entity/Item rule reach the collection's
    # grant via the item's top-level collection_grant_permissions association rather than nesting
    # through collection. This keeps the `collection_permissions` association joined at most twice
    # across the whole Entity ruleset (Collection + Essence paths); a third occurrence — which the
    # nested Item form added — made CanCanCan mis-alias the deepest join and produce invalid SQL
    # (NABU-QK: "Unknown column 'collection_permissions_collections_2_3.user_id'").
    can %i[read data], Item, collection_grant_permissions: { user_id: user.id, level: 'read' }
    can :read, Entity, entity_type: 'Item', item: { collection_grant_permissions: { user_id: user.id, level: 'read' } }

    can :manage, Item, collection_grant_permissions: { user_id: user.id, level: 'edit' }
    can :read, Entity, entity_type: 'Item', item: { collection_grant_permissions: { user_id: user.id, level: 'edit' } }
    can :manage, Item, item_permissions: { user_id: user.id, level: 'edit' }
    can :read, Entity, entity_type: 'Item', item: { item_permissions: { user_id: user.id, level: 'edit' } }

    can :public_ro_crate, Item, item_permissions: { user_id: user.id }
    can :public_ro_crate, Item, collection_grant_permissions: { user_id: user.id }
    cannot %i[destroy private_ro_crate], Item

    can :advanced_search, Item
    can :new_report, Item
    can :send_report, Item
    can :report_sent, Item

    cannot :search_csv, Item
    cannot :bulk_edit, Item
    cannot :bulk_update, Item

    cannot :essences_csv, Collection
    cannot :essences_csv, Item

    #############
    # Essence
    #############

    open_public_item = { private: false, collection: { private: false }, access_condition: { name: 'Open (subject to agreeing to PDSC access conditions)' } }
    can %i[read download display entities], Essence, item: open_public_item
    can %i[read download], Entity, entity_type: 'Essence', essence: { item: open_public_item }
    can %i[read download display], Essence, item: { collection: { collection_permissions: { user_id: user.id, level: 'edit' } } }
    can %i[read download], Entity, entity_type: 'Essence', essence: { item: { collection: { collection_permissions: { user_id: user.id, level: 'edit' } } } }
    can %i[read download display], Essence, item: { collection: { collection_permissions: { user_id: user.id, level: 'read' } } }
    can %i[read download], Entity, entity_type: 'Essence', essence: { item: { collection: { collection_permissions: { user_id: user.id, level: 'read' } } } }
    can %i[read download display], Essence, item: { item_permissions: { user_id: user.id, level: 'edit' } }
    can %i[read download], Entity, entity_type: 'Essence', essence: { item: { item_permissions: { user_id: user.id, level: 'edit' } } }
    can %i[read download display], Essence, item: { item_permissions: { user_id: user.id, level: 'read' } }
    can %i[read download], Entity, entity_type: 'Essence', essence: { item: { item_permissions: { user_id: user.id, level: 'read' } } }

    can :create, Comment, commentable: { private: false }

    #############
    # EssenceAnnotation
    #############

    can :manage, EssenceAnnotation, target_essence: { item: { item_permissions: { user_id: user.id, level: 'edit' } } }
    can :manage, EssenceAnnotation, target_essence: { item: { collection: { collection_permissions: { user_id: user.id, level: 'edit' } } } }
  end
end
# rubocop:enable Metrics/AbcSize,Metrics/MethodLength
