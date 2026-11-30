package com.ngocdevv.nativecook.gallery

/** A child category of this app with its blocks, in registry order. */
class GalleryCategory(val id: String, val name: String, val group: GalleryGroup, val blocks: List<Block>)

/** A parent category; holds only the children that have blocks in this app. */
class GalleryGroup(val id: String, val name: String) {
    lateinit var categories: List<GalleryCategory>
        internal set
}

/**
 * The parent → child → blocks tree of categories.json, as on the website, with every category that
 * has no block in this app (and every parent left empty by that) taken out.
 */
object GalleryTree {
    val groups: List<GalleryGroup>
    private val categoryById: Map<String, GalleryCategory>
    private val categoryOfSlug: Map<String, GalleryCategory>

    init {
        val byTitle = blockRegistry.groupBy { it.category }
        val built = mutableListOf<GalleryGroup>()
        for (group in blockCategoryGroups) {
            val node = GalleryGroup(group.id, group.name)
            node.categories = group.categories.mapNotNull { category ->
                val blocks = byTitle[category.title].orEmpty()
                if (blocks.isEmpty()) null else GalleryCategory(category.id, category.name, node, blocks)
            }
            if (node.categories.isNotEmpty()) built += node
        }
        groups = built
        val all = built.flatMap { it.categories }
        categoryById = all.associateBy { it.id }
        categoryOfSlug = buildMap { all.forEach { c -> c.blocks.forEach { put(it.slug, c) } } }
    }

    val blockCount: Int get() = blockRegistry.size

    fun category(id: String?): GalleryCategory? = id?.let(categoryById::get)

    fun categoryOf(block: Block): GalleryCategory? = categoryOfSlug[block.slug]

    fun block(slug: String?): Block? = slug?.let { s -> blockRegistry.firstOrNull { it.slug == s } }

    /** Blocks whose name or spec holds every word of [query]; names that match come first. */
    fun search(query: String): List<Block> {
        val words = query.trim().lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty()) return emptyList()
        val hits = blockRegistry.filter { block ->
            val text = "${block.name} ${block.spec}".lowercase()
            words.all { it in text }
        }
        return hits.sortedBy { block -> if (words.all { it in block.name.lowercase() }) 0 else 1 }
    }
}

fun plural(count: Int, word: String) = "$count ${if (count == 1) word else "${word}s"}"
