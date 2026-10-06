import re
import unicodedata
from html import unescape
from urllib.parse import urlparse
from urllib.request import (
    Request,
    urlopen,
)

from ddgs import DDGS
from lxml import html


def _fold(text):
    text = unicodedata.normalize(
        "NFKD",
        str(text or ""),
    )

    text = "".join(
        char
        for char in text
        if not unicodedata.combining(char)
    )

    text = text.casefold()

    text = re.sub(
        r"[^\w\s]",
        " ",
        text,
        flags=re.UNICODE,
    )

    return re.sub(
        r"\s+",
        " ",
        text,
    ).strip()


def _tokens(text):
    stop_words = {
        "a",
        "an",
        "the",
        "is",
        "are",
        "was",
        "were",
        "be",
        "been",
        "being",
        "of",
        "to",
        "for",
        "and",
        "or",
        "in",
        "on",
        "at",
        "by",
        "with",
        "from",
        "as",
        "it",
        "this",
        "that",
        "what",
        "why",
        "how",
        "when",
        "where",
        "who",
        "which",
        "do",
        "does",
        "did",
        "can",
        "could",
        "would",
        "should",
        "tell",
        "explain",
        "more",
        "about",
    }

    return {
        token
        for token in _fold(text).split()
        if (
            len(token) >= 3
            and token not in stop_words
        )
    }


def _sentence_score(
    sentence,
    query_tokens,
):
    sentence_folded = _fold(sentence)
    sentence_tokens = set(
        sentence_folded.split()
    )

    if not sentence_tokens:
        return 0.0

    overlap = (
        len(
            query_tokens
            & sentence_tokens
        )
        / max(
            len(query_tokens),
            1,
        )
    )

    score = overlap

    if (
        45
        <= len(sentence)
        <= 420
    ):
        score += 0.08

    return score


def _clean_text(text):
    text = unescape(
        str(text or "")
    )

    text = re.sub(
        r"\s+",
        " ",
        text,
    )

    return text.strip()


class WebRetriever:
    def __init__(
        self,
        timeout=6,
        max_page_chars=50000,
    ):
        self.timeout = timeout
        self.max_page_chars = (
            max_page_chars
        )

    @staticmethod
    def _valid_url(url):
        if not url:
            return False

        try:
            parsed = urlparse(url)
        except Exception:
            return False

        if parsed.scheme not in {
            "http",
            "https",
        }:
            return False

        blocked_hosts = {
            "youtube.com",
            "www.youtube.com",
            "youtu.be",
            "facebook.com",
            "www.facebook.com",
            "instagram.com",
            "www.instagram.com",
            "tiktok.com",
            "www.tiktok.com",
            "pinterest.com",
            "www.pinterest.com",
        }

        return (
            parsed.netloc.casefold()
            not in blocked_hosts
        )

    def _fetch_page_text(
        self,
        url,
    ):
        try:
            request = Request(
                url,
                headers={
                    "User-Agent": (
                        "Mozilla/5.0 "
                        "(compatible; "
                        "VedaBot/1.0)"
                    ),
                    "Accept": (
                        "text/html,"
                        "application/xhtml+xml"
                    ),
                },
            )

            with urlopen(
                request,
                timeout=self.timeout,
            ) as response:
                content_type = (
                    response.headers.get(
                        "Content-Type",
                        "",
                    )
                )

                if (
                    "text/html"
                    not in content_type
                ):
                    return ""

                raw = response.read(
                    self.max_page_chars
                )

            document = html.fromstring(
                raw
            )

            for bad in document.xpath(
                "//script|//style|//noscript|"
                "//nav|//footer|//header"
            ):
                parent = bad.getparent()

                if parent is not None:
                    parent.remove(bad)

            paragraphs = document.xpath(
                "//main//p/text()"
                " | //article//p/text()"
                " | //p/text()"
            )

            cleaned = [
                _clean_text(item)
                for item in paragraphs
            ]

            cleaned = [
                item
                for item in cleaned
                if len(item) >= 35
            ]

            return " ".join(
                cleaned
            )[:self.max_page_chars]

        except Exception:
            return ""

    def _best_passages(
        self,
        query,
        text,
        limit=3,
    ):
        if not text:
            return []

        query_tokens = _tokens(
            query
        )

        sentences = re.split(
            r"(?<=[.!?])\s+",
            text,
        )

        scored = []

        for sentence in sentences:
            sentence = _clean_text(
                sentence
            )

            if not (
                45
                <= len(sentence)
                <= 500
            ):
                continue

            score = _sentence_score(
                sentence,
                query_tokens,
            )

            if score <= 0:
                continue

            scored.append(
                (
                    score,
                    sentence,
                )
            )

        scored.sort(
            key=lambda item: item[0],
            reverse=True,
        )

        selected = []
        seen = set()

        for score, sentence in scored:
            folded = _fold(sentence)

            if folded in seen:
                continue

            seen.add(folded)

            selected.append({
                "text": sentence,
                "score": float(score),
            })

            if len(selected) >= limit:
                break

        return selected

    def search(
        self,
        query,
        max_results=6,
    ):
        try:
            raw_results = list(
                DDGS().text(
                    query,
                    max_results=max_results,
                )
            )
        except Exception as exc:
            return {
                "ok": False,
                "query": query,
                "results": [],
                "error": str(exc),
            }

        evidence = []

        for rank, result in enumerate(
            raw_results,
            start=1,
        ):
            title = _clean_text(
                result.get(
                    "title",
                    "",
                )
            )

            url = _clean_text(
                result.get(
                    "href",
                    "",
                )
            )

            snippet = _clean_text(
                result.get(
                    "body",
                    "",
                )
            )

            if not self._valid_url(
                url
            ):
                continue

            page_text = (
                self._fetch_page_text(
                    url
                )
            )

            passages = (
                self._best_passages(
                    query,
                    page_text,
                    limit=3,
                )
            )

            # Search snippets remain useful when
            # a website blocks automated reading.
            if (
                not passages
                and snippet
            ):
                passages = [{
                    "text": snippet,
                    "score":
                        _sentence_score(
                            snippet,
                            _tokens(query),
                        ),
                }]

            if not passages:
                continue

            domain = (
                urlparse(url)
                .netloc
                .removeprefix("www.")
            )

            evidence.append({
                "title": title,
                "url": url,
                "domain": domain,
                "rank": rank,
                "snippet": snippet,
                "passages": passages,
            })

        return {
            "ok": bool(evidence),
            "query": query,
            "results": evidence,
            "error": None,
        }


if __name__ == "__main__":
    retriever = WebRetriever()

    result = retriever.search(
        "Arya Samaj Vedic Morning Prayer purpose"
    )

    print(
        "===== VEDABOT WEB RETRIEVER ====="
    )

    print(
        "ok:",
        result["ok"],
    )

    for item in result["results"]:
        print()
        print(
            "TITLE:",
            item["title"],
        )
        print(
            "DOMAIN:",
            item["domain"],
        )
        print(
            "URL:",
            item["url"],
        )

        for passage in item[
            "passages"
        ]:
            print(
                "-",
                passage["text"],
            )
