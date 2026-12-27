# A small inverted index (lesson 80): every query word must appear; rank by count.
class Index:
    private postings: Map[str, Map[int, int]]
    private titles: List[str]

    def init(self):
        self.postings = new Map[str, Map[int, int]]()
        self.titles = new List[str]()

    def add(self, title: str, text: str) -> int:
        id = self.titles.size()
        self.titles.add(title)
        for w in Index.words(title + " " + text):
            if not self.postings.has(w):
                self.postings[w] = new Map[int, int]()
            m = self.postings[w]
            if m.has(id):
                m[id] = m[id] + 1
            else:
                m[id] = 1
        return id

    def search(self, query: str) -> List[str]:
        terms = Index.words(query)
        out = new List[str]()
        if terms.isEmpty():
            return out
        scores = new Map[int, int]()
        first = true
        for t in terms:
            if not self.postings.has(t):
                return out
            m = self.postings[t]
            next = new Map[int, int]()
            for id in m.keys():
                if first:
                    next[id] = m[id]
                elif scores.has(id):
                    next[id] = scores[id] + m[id]
            scores = next
            first = false
        ids = scores.keys()
        ids.sort()
        for i in range(1, ids.size()):
            j = i
            while j > 0 and scores[ids[j]] > scores[ids[j - 1]]:
                tmp = ids[j]
                ids[j] = ids[j - 1]
                ids[j - 1] = tmp
                j -= 1
        for id in ids:
            out.add(self.titles[id])
        return out

    static def words(text: str) -> List[str]:
        out = new List[str]()
        cur = ""
        t = text.lower() + " "
        for i in range(t.length()):
            c = t.charAt(i)
            if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
                cur += c
            elif cur.length() > 0:
                out.add(cur)
                cur = ""
        return out
