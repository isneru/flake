package dev.neru.stickers

import java.security.MessageDigest

const val PER_PACK = 30
const val MIN_PACK = 3
const val NONE = ""

data class Pack(val id: String, val category: String, val number: Int, val stickers: List<String>, val retired: Boolean = false) {
    val name = if (retired) "Old pack" else label(category) + if (number > 1) " $number" else ""
}

fun label(category: String) = category.ifEmpty { "Uncategorized" }

fun digest(bytes: ByteArray) = MessageDigest.getInstance("SHA-1").digest(bytes).take(8).joinToString("") { "%02x".format(it) }

fun plan(all: List<String>, of: Map<String, String>, names: List<String>, old: List<Pack>): List<Pack> {
    val planned = (listOf(NONE) + names).flatMap { category ->
        val wanted = all.filterTo(LinkedHashSet()) { (of[it] ?: NONE) == category }
        val need = if (wanted.size < MIN_PACK) 0 else (wanted.size + PER_PACK - 1) / PER_PACK
        val packs = old.filter { !it.retired && it.category == category }.map { it to it.stickers.filterTo(mutableListOf()) { id -> id in wanted } }.toMutableList()
        while (packs.size > need) packs.remove(packs.minWith(compareBy({ it.second.size }, { -it.first.number })))
        while (packs.size < need) {
            val number = generateSequence(1) { it + 1 }.first { n -> packs.none { it.first.number == n } }
            packs += Pack("", category, number, emptyList()) to mutableListOf()
        }
        val rest = ArrayDeque(wanted - packs.flatMap { it.second }.toSet())
        packs.forEach { (_, stickers) -> while (stickers.size < PER_PACK && rest.isNotEmpty()) stickers += rest.removeFirst() }
        packs.forEach { (_, stickers) -> while (stickers.size < MIN_PACK) stickers += packs.maxBy { it.second.size }.second.removeLast() }
        packs.map { (pack, stickers) -> pack.copy(stickers = stickers) }
    }
    val used = planned.mapTo(HashSet()) { it.id }
    val free = ArrayDeque(old.map { it.id }.filter { it !in used })
    val taken = old.mapTo(HashSet()) { it.id }
    val placed = planned.map { pack ->
        if (pack.id.isNotEmpty()) return@map pack
        val id = free.removeFirstOrNull() ?: generateSequence(1) { it + 1 }.map { "pack$it" }.first { it !in taken }
        taken += id
        pack.copy(id = id)
    }
    return placed + if (all.size < MIN_PACK) emptyList() else free.map { Pack(it, NONE, 0, all.take(MIN_PACK), true) }
}
