-- Pure-Lua offline curated graded i+1 French micro-stories (A1 -> C1).
local M = {}

M.STORIES = {
  A1 = {
    id = "story-a1-boulangerie",
    cefr = "A1",
    title = "Un matin à la boulangerie",
    fr_paragraphs = {
      "Bonjour ! Ce matin, j'ai faim, donc je vais à la boulangerie.",
      "Il y a beaucoup de monde, mais ça va vite.",
      "La boulangère me sourit : « Bonjour monsieur, comment ça va ? »",
      "« Ça va bien, merci ! Je veux un croissant chaud et du pain, s'il vous plaît. »",
      "Elle répond : « Voilà ! Et avec ceci ? » — « Rien d'autre, merci beaucoup ! »",
      "Dans la rue, je bois un café. C'est simple, mais c'est bon.",
    },
    en_paragraphs = {
      "Hello! This morning, I am hungry, so I am going to the bakery.",
      "There are a lot of people, but it moves fast.",
      "The baker smiles at me: 'Hello sir, how are you?'",
      "'I'm doing well, thanks! I want a warm croissant and some bread, please.'",
      "She replies: 'Here you go! Anything else?' — 'Nothing else, thank you very much!'",
      "In the street, I drink a coffee. It's simple, but it's good.",
    },
    vocab_notes = {
      "donc = therefore/so (Descartes pattern: J'ai faim, donc je vais...)",
      "il y a beaucoup de monde = there are lots of people (spoken: y'a plein de monde)",
      "Et avec ceci ? = Anything else? (classic French shop phrase)",
    },
    questions = {
      { question = "Pourquoi est-ce que le narrateur va à la boulangerie ?", answer_key = "faim", hint = "Sentence 1: j'ai ___" },
      { question = "Qu'est-ce qu'il achète à la boulangerie ? (nommez un aliment)", answer_key = "croissant", hint = "Sentence 4: un ___ chaud ou du pain" },
    },
  },
  A2 = {
    id = "story-a2-train",
    cefr = "A2",
    title = "Le train en retard (Spoken vs. Written)",
    fr_paragraphs = {
      "Hier soir, il pleuvait fort quand je suis arrivé à la gare.",
      "Du coup, mon train s'est arrêté vingt minutes avant Lyon.",
      "Mon voisin m'a dit : « Bah en fait, y'a un problème sur la voie. T'inquiète, ça va repartir. »",
      "J'avais pas besoin de ce retard, mais j'ai lu un chapitre du Petit Prince.",
      "Quand je suis enfin descendu, mon ami m'attendait dehors avec un parapluie.",
      "« Laisse tomber la pluie, m'a-t-il dit, on va manger chaud ! »",
    },
    en_paragraphs = {
      "Yesterday evening, it was raining hard when I arrived at the station.",
      "As a result, my train stopped twenty minutes before Lyon.",
      "My neighbor told me: 'Well actually, there's a problem on the track. Don't worry, it'll start moving again.'",
      "I didn't need this delay, but I read a chapter of The Little Prince.",
      "When I finally got off, my friend was waiting outside with an umbrella.",
      "'Forget the rain,' he told me, 'let's go eat something hot!'",
    },
    vocab_notes = {
      "il pleuvait (imparfait) vs je suis arrivé (passé composé)",
      "du coup / bah en fait / y'a / t'inquiète / laisse tomber = authentic spoken French",
    },
    questions = {
      { question = "Quel temps faisait-il quand le narrateur est arrivé à la gare ?", answer_key = "pleuvait", hint = "Sentence 1: il ___ fort" },
      { question = "Qu'est-ce que le narrateur a fait pendant le retard ?", answer_key = "lu", hint = "Sentence 4: il a ___ un chapitre du Petit Prince" },
    },
  },
  B1 = {
    id = "story-b1-debat",
    cefr = "B1",
    title = "Un débat sur les mathématiques et les langues",
    fr_paragraphs = {
      "Si j'avais plus de temps libre, j'étudierais la musique autant que le français.",
      "Hier, dans un café, mon amie Claire m'a rappelé une phrase de Poincaré : faire des mathématiques, c'est donner le même nom à des choses différentes.",
      "« Pour apprendre une langue, a-t-elle ajouté, c'est pareil : on reconnaît la même structure dans des phrases nouvelles. »",
      "Quoi qu'il arrive, nous savons qu'on ne progresse pas en mémorisant une seule citation par cœur.",
      "Demain, nous nous retrouverons pour parler uniquement en français pendant trente minutes, sans traduire.",
    },
    en_paragraphs = {
      "If I had more free time, I would study music as much as French.",
      "Yesterday, in a café, my friend Claire reminded me of Poincaré: doing math is giving the same name to different things.",
      "'For learning a language,' she added, 'it's the same: you recognize the same structure inside new sentences.'",
      "Whatever happens, we know you don't improve by memorizing a single quote by heart.",
      "Tomorrow, we will meet up to speak only in French for thirty minutes, without translating.",
    },
    vocab_notes = {
      "Si j'avais (imparfait) -> j'étudierais (conditional)",
      "Quoi qu'il arrive = whatever happens",
    },
    questions = {
      { question = "Selon Claire, quel est le point commun entre les maths et les langues ?", answer_key = "structure", hint = "Sentence 3: reconnaître la même ___" },
      { question = "Combien de minutes vont-ils parler uniquement en français demain ?", answer_key = "trente", hint = "Sentence 5: pendant ___ minutes" },
    },
  },
  B2 = {
    id = "story-b2-nuance",
    cefr = "B2",
    title = "L'art de nuancer sans s'énerver",
    fr_paragraphs = {
      "Bien que les débats publics soient souvent bruyants, il convient de nuancer avant de juger.",
      "À mon sens, aucune idée ne mérite qu'on la rejette sans l'avoir réellement écoutée.",
      "Comme l'écrivait Tocqueville, il n'y a rien de plus fécond en merveilles que l'art d'être libre — à condition qu'on accepte le désaccord.",
      "En conversation familière, on dirait plutôt : « Franchement, c'est pas tout noir ou tout blanc, faut creuser un peu. »",
      "Passer d'un registre soutenu à la langue de la rue sans hésiter, voilà le signe qu'une langue vous appartient vraiment.",
    },
    en_paragraphs = {
      "Although public debates are often noisy, it is fitting to add nuance before judging.",
      "In my view, no idea deserves to be rejected without having truly listened to it.",
      "As Tocqueville wrote, nothing is more fertile in wonders than the art of being free — provided one accepts disagreement.",
      "In casual speech: 'Honestly, it's not all black or white, you gotta dig a bit.'",
      "Switching from formal register to street language without hesitating—that shows a language truly belongs to you.",
    },
    vocab_notes = {
      "Bien que ... soient / à condition qu'on accepte = B2 subjunctive triggers",
      "creuser = literally 'to dig', figuratively 'to look deeper'",
    },
    questions = {
      { question = "À quelle condition l'art d'être libre fonctionne-t-il selon le texte ?", answer_key = "désaccord", hint = "Sentence 3: à condition qu'on accepte le ___" },
      { question = "Quel est le signe qu'une langue vous appartient vraiment ?", answer_key = "registre", hint = "Sentence 5: passer d'un ___ soutenu à la langue de la rue" },
    },
  },
  C1 = {
    id = "story-c1-bibliotheque",
    cefr = "C1",
    title = "La bibliothèque d'hiver",
    fr_paragraphs = {
      "Il ouvrit le vieux volume de Montaigne, parcourut deux pages et sourit : mieux vaut une tête bien faite qu'une tête bien pleine.",
      "Dehors, la neige tombait silencieusement sur les toits, mais au milieu de l'hiver demeurait en lui cette clarté qu'évoquait Camus.",
      "Loin de le décourager, la difficulté d'une syntaxe classique n'avait fait qu'aiguiser son goût pour la précision.",
      "Quoi qu'il en soit, on ne saurait confondre l'érudition sèche avec la musique vivante d'une langue parlée chaque matin.",
    },
    en_paragraphs = {
      "He opened the old volume of Montaigne, skimmed two pages, and smiled: better a well-made head than a well-filled one.",
      "Outside, snow fell silently on the roofs, yet in the midst of winter there remained within him that clarity Camus spoke of.",
      "Far from discouraging him, the difficulty of classical syntax had only sharpened his taste for precision.",
      "Be that as it may, one cannot confuse dry erudition with the living music of a language spoken every morning.",
    },
    vocab_notes = {
      "ouvrit, parcourut, sourit = passé simple narrative sequence",
      "on ne saurait + inf. = literary C1/C2 'one cannot possibly'",
    },
    questions = {
      { question = "Quel auteur est ouvert au début du texte ?", answer_key = "Montaigne", hint = "Sentence 1: le vieux volume de ___" },
      { question = "Qu'est-ce qu'on ne saurait confondre avec la musique vivante d'une langue ?", answer_key = "érudition", hint = "Sentence 4: l'___ sèche" },
    },
  },
}

function M.get_offline(target)
  local k = vim.trim(target or "A1"):upper():sub(1, 2)
  if k == "C2" then k = "C1" end
  return M.STORIES[k] or M.STORIES.A1
end

return M
