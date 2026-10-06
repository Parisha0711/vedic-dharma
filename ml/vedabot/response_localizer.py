import re


def localize_greeting(
    english_answer,
    language,
):
    if language == "fr":
        return (
            "Namaste 🙏 Je suis VedaBot. "
            "Je peux t'aider à explorer les "
            "mantras, bhajans, festivals, "
            "ensembles de prières et ressources "
            "védiques vérifiés dans Vedic Dharma."
        )

    if language == "mfe":
        return (
            "Namaste 🙏 Mo VedaBot. "
            "Mo kapav ed twa explore bann "
            "mantra, bhajan, festival, "
            "prayer set ek resours Vedik "
            "ki finn verifie dan Vedic Dharma."
        )

    return english_answer


def _library_counts(
    english_answer,
):
    match = re.search(
        (
            r"currently contains\s+"
            r"(\d+)\s+mantras,\s+"
            r"(\d+)\s+festivals,\s+"
            r"(\d+)\s+prayer sets,\s+"
            r"(\d+)\s+Vedic resources"
        ),
        str(
            english_answer or ""
        ),
        flags=re.IGNORECASE,
    )

    if not match:
        return None

    return tuple(
        int(value)
        for value in match.groups()
    )


def localize_capabilities(
    english_answer,
    language,
):
    if language not in {
        "fr",
        "mfe",
    }:
        return english_answer

    counts = _library_counts(
        english_answer
    )

    if counts:
        (
            mantras,
            festivals,
            prayer_sets,
            resources,
        ) = counts
    else:
        mantras = "plusieurs"
        festivals = "plusieurs"
        prayer_sets = "plusieurs"
        resources = "plusieurs"

    if language == "fr":
        mantra_word = (
            "mantra"
            if mantras == 1
            else "mantras"
        )

        festival_word = (
            "festival"
            if festivals == 1
            else "festivals"
        )

        prayer_word = (
            "ensemble de prières"
            if prayer_sets == 1
            else "ensembles de prières"
        )

        resource_word = (
            "ressource védique"
            if resources == 1
            else "ressources védiques"
        )

        return (
            "Je peux t'aider à explorer le "
            "contenu vérifié actuellement "
            "disponible dans Vedic Dharma.\n\n"
            f"Ma bibliothèque structurée contient "
            f"actuellement {mantras} {mantra_word}, "
            f"{festivals} {festival_word}, "
            f"{prayer_sets} {prayer_word} et "
            f"{resources} {resource_word}.\n\n"
            "Je peux suivre un même sujet au fil "
            "de la conversation, gérer certaines "
            "fautes de frappe, afficher les "
            "significations enregistrées, le texte "
            "original, les translittérations et les "
            "sources, développer le contenu des "
            "ensembles de prières et rechercher "
            "dans le corpus vérifié lorsque les "
            "données structurées ne suffisent pas."
        )

    return (
        "Mo kapav ed twa explore konteni "
        "verifie ki disponib dan Vedic Dharma.\n\n"
        f"Mo bibliotek structure ena "
        f"{mantras} mantra, "
        f"{festivals} festival, "
        f"{prayer_sets} prayer set ek "
        f"{resources} resours Vedik.\n\n"
        "Mo kapav gard mem size pandan "
        "konversasion, konpran sertin fot "
        "dan lekritir, montre sinifikasion "
        "ki finn anrezistre, text original, "
        "transliterasion ek bann source, "
        "montre seki ena dan bann prayer set, "
        "ek rod dan corpus verifie kan "
        "done structure pa ase."
    )


def localize_invention_refusal(
    language,
):
    if language == "fr":
        return (
            "Je n'ai pas suffisamment "
            "d'informations vérifiées dans la "
            "base de connaissances Vedic Dharma "
            "pour créer ou présenter un contenu "
            "religieux inventé comme authentique."
        )

    if language == "mfe":
        return (
            "Mo pena ase linformasion verifie "
            "dan baz konesans Vedic Dharma pou "
            "kree ouswa prezant enn konteni "
            "relizie invente kouma enn konteni "
            "otantik."
        )

    return (
        "I don't have enough verified "
        "information in the Vedic Dharma "
        "knowledge base to create or present "
        "invented religious content as authentic."
    )


def localize_abstention(
    language,
):
    if language == "fr":
        return (
            "Je n'ai pas trouvé suffisamment "
            "d'informations vérifiées dans la "
            "base de connaissances Vedic Dharma "
            "pour répondre de manière fiable."
        )

    if language == "mfe":
        return (
            "Mo pa finn trouv ase linformasion "
            "verifie dan baz konesans Vedic Dharma "
            "pou reponn sa avek ase fiabilite."
        )

    return (
        "I couldn't find enough verified "
        "information in the Vedic Dharma "
        "knowledge base to answer that reliably."
    )


def localize_record_answer(
    answer,
    language,
    *,
    policy,
    title=None,
    source=None,
):
    """
    Localize only VedaBot's framing.

    Verified religious/source text remains
    exactly as stored in the knowledge base.
    """

    if language not in {
        "fr",
        "mfe",
    }:
        return answer

    answer = str(
        answer or ""
    ).strip()

    title = str(
        title or ""
    ).strip()

    source = str(
        source or ""
    ).strip()

    if policy in {
        "original_text",
        "transliteration",
    }:
        return answer

    if policy == "source":
        if language == "fr":
            if source:
                return (
                    f"La source enregistrée pour "
                    f"{title or 'ce contenu'} est : "
                    f"{source}"
                )

            return (
                "Aucune source vérifiée n'est "
                "actuellement enregistrée pour "
                "ce contenu."
            )

        if source:
            return (
                f"Source ki finn anrezistre pou "
                f"{title or 'sa konteni-la'} se: "
                f"{source}"
            )

        return (
            "Pena okenn source verifie ki "
            "anrezistre pou sa konteni-la."
        )

    if policy == "meaning":
        if language == "fr":
            return (
                "Voici la signification enregistrée "
                "dans Vedic Dharma. Le texte vérifié "
                "est actuellement stocké en anglais :"
                "\n\n"
                f"{answer}"
            )

        return (
            "Ala sinifikasion ki finn anrezistre "
            "dan Vedic Dharma. Text verifie la "
            "aktyelman anrezistre an Angle:"
            "\n\n"
            f"{answer}"
        )

    if policy == "contents":
        if language == "fr":
            return (
                "Voici la séquence enregistrée dans "
                "Vedic Dharma. Le contenu ci-dessous "
                "est conservé tel qu'il est stocké :"
                "\n\n"
                f"{answer}"
            )

        return (
            "Ala sekans ki finn anrezistre dan "
            "Vedic Dharma. Konteni anba finn garde "
            "parey kouma li finn anrezistre:"
            "\n\n"
            f"{answer}"
        )

    if language == "fr":
        return (
            "Voici le contenu vérifié actuellement "
            "enregistré dans Vedic Dharma :"
            "\n\n"
            f"{answer}"
        )

    return (
        "Ala konteni verifie ki aktyelman "
        "anrezistre dan Vedic Dharma:"
        "\n\n"
        f"{answer}"
    )
