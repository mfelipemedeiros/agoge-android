package br.com.agoge.agoge

/** Informação mínima de um nó de acessibilidade (ids de view e textos visíveis). */
data class NodeInfo(val viewId: String?, val text: String?, val description: String?)

/** Detecta telas de vídeo curto (Shorts/Reels...) por id de view ou, como 2º sinal, por texto. */
object ShortFormEngine {

    fun isShortForm(d: ShortFormDetector, nodes: List<NodeInfo>): Boolean {
        for (n in nodes) {
            val id = n.viewId?.substringAfter(":id/")
            if (id != null && d.viewIds.any { it == id }) return true
        }
        // Segundo sinal: o texto/descrição do nó selecionado traz o nome da aba.
        for (n in nodes) {
            val t = listOfNotNull(n.text, n.description).joinToString(" ").lowercase()
            if (t.isNotEmpty() && d.texts.any { t == it.lowercase() }) return true
        }
        return false
    }
}
