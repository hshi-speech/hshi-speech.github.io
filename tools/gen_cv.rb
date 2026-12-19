# Generates the LaTeX CV from the website data, so the CV and the site cannot drift apart.
#   ruby tools/gen_cv.rb [output.tex] [private.yml ...]     (default output: ../CV_hshi/main_v2.tex)
# Sources: _data/profile.yml, _data/publications.yml, tools/cv_preamble.tex.
# Optional private files are merged in order. They are kept outside this public repository and
# can add: `under_review` (unpublished submissions), `advisors` (a line under a degree),
# `fellows` (a Selected Collaborators section, plus a dagger after those names in the lists),
# and `hide_sections` (sections written as comments; currently "Fellowships and Honors").
# Without any, the result is the public CV that the website links to.
require "yaml"

repo = File.expand_path("..", __dir__)
out  = ARGV[0] || File.expand_path("../CV_hshi/main_v2.tex", repo)
pubs = YAML.load_file(File.join(repo, "_data/publications.yml"))
prof = YAML.load_file(File.join(repo, "_data/profile.yml"))
PRIV = (ARGV[1..] || []).map { |f| YAML.load_file(f) }.reduce({}, :merge)
FELLOWS  = (PRIV["fellows"] || [])
FELLOW_NAMES = FELLOWS.map { |f| f["name"] }
UR    = PRIV["under_review"]
# Preprints that the private file lists under review move to that section.
MOVED = UR && UR["show"] ? UR["items"].map { |u| u["id"] }.compact : []

def tex(s)
  s.to_s.gsub("&", "\\\\&").gsub("%", "\\%").gsub("#", "\\#").gsub("_", "\\_")
   .gsub(" – ", "--").gsub("–", "--").gsub("×", "$\\times$")
end

def authors(p)
  a = p["authors"].split(", ").map { |n| n == "Hao Shi" ? "\\me" : tex(n) + (FELLOW_NAMES.include?(n) ? "\\fellow" : "") }
  a.size > 1 ? a[0..-2].join(", ") + ", and " + a[-1] : a[0]
end

def venue(p)
  v = p["venue_full"]
  return "#{tex(v)}, #{p["year"]}" if p["type"] == "preprint"
  return "in \\emph{#{tex($1)}}, #{p["year"]}, to appear" if v =~ /\A(.*?)\s*\(to appear\)\z/
  name, rest = v.split(/, (?=vol\.|no\.|pp\.)/, 2)
  s = "\\emph{#{tex(name)}}"
  s = "in " + s if name.start_with?("Proc.")
  s += ", #{tex(rest)}" if rest
  "#{s}, #{p["year"]}"
end

# Keys: [J5] .. [J1], [C30] .. [C1], [P5] .. [P1], newest first; [U..] for papers under review.
KEYS = {}
moved, pubs = pubs.partition { |p| MOVED.include?(p["id"]) }
lists = {}
{ "journal" => "J", "conference" => "C", "preprint" => "P" }.each do |type, letter|
  ps = pubs.select { |p| p["type"] == type }
  lists[type] = ps.each_with_index.map do |p, i|
    key = KEYS[p["id"]] = "#{letter}#{ps.size - i}"
    "\\item[{\\pubkey{#{key}}}] #{p["selected"] ? "\\rep " : ""}#{authors(p)},\n``#{tex(p["title"])},''\n#{venue(p)}."
  end.join("\n\n")
end

UR["items"].each_with_index { |u, i| KEYS[u["id"]] = "U#{UR["items"].size - i}" if u["id"] } if UR && UR["show"]

# "text {id} {id2}; more {id3}" -> "text [C26, C29]; more [P3]"
def cite(s)
  tex(s).gsub(/\{([^}]+)\}(?:\s*\{[^}]+\})*/) do |m|
    ids = m.scan(/\{([^}]+)\}/).flatten.map { |i| i.gsub("\\_", "_") }
    "[" + ids.map { |i| KEYS.fetch(i) { abort "unknown paper id: #{i}" } }.join(", ") + "]"
  end
end

def entry(label, body) = "\\serviceentry{#{tex(label)}}{#{body}}"

edu = prof["education"].map do |e|
  detail = []
  adv = (PRIV["advisors"] || {})[e["title"]]
  detail << "Advisor: #{tex(adv)}." if adv
  detail << "#{tex(e["lab"])}." if e["lab"]
  detail << "Thesis: \\href{#{e["thesis_url"]}}{\\emph{#{tex(e["thesis"])}}}." if e["thesis"]
  "\\cventry{#{tex(e["date"])}}{#{tex(e["title"])}}{#{tex([e["dept"], e["org"]].compact.join(", "))}}{#{tex(e["place"])}}{#{detail.join(" ")}}"
end.join("\n")

exp = prof["experience"].map do |e|
  detail = tex(e["note"]) + "." + (e["cv_note"] ? " " + cite(e["cv_note"]) : "")
  "\\cventry{#{tex(e["date"])}}{#{tex(e["title"])}}{#{tex(e["org"])}}{#{tex(e["place"])}}{#{detail}}"
end.join("\n")

service = prof["service"].map do |s|
  rows = s["items"].map do |i|
    t = i["role"] ? "\\textbf{#{tex(i["role"])}}, #{tex(i["text"])}" : tex(i["text"])
    t += ": ``#{tex(i["quoted"])}''" if i["quoted"]
    t + (t.end_with?("''") ? "" : ".")
  end
  entry(s["label"], rows.join("\\par\\smallskip\n"))
end.join("\n")
service = service.gsub("''\\par", ".''\\par").gsub(/''\}$/, ".''}")

# A private file may carry its own `mentoring` list, which then replaces the public one.
mentoring = entry("Students", (PRIV["mentoring"] || prof["mentoring"]).map do |m|
  joint = m["papers"] ? " (joint work: [#{m["papers"].map { |i| KEYS.fetch(i) }.join(", ")}])" : ""
  line = "#{tex(m["name"])}, #{tex(m["affiliation"])}#{joint}."
  m["show"] == false ? "% #{line}" : line
end.join("\\par\n"))
# A hidden entry is a comment line: keep the closing brace on its own line, and no \par before it.
mentoring = mentoring.gsub(/\\par\n(% [^\n]*)/, "\n\\1").sub(/\}\z/, "\n}")

honors = prof["honors"].map do |h|
  years = h["date"].scan(/\d{4}/).uniq.join("--")
  entry(years, "#{tex(h["text"])}, #{tex(h["date"])}.")
end.join("\n")

software = prof["cv_software"].map do |s|
  links = s["links"].map { |l| "\\href{#{l["url"]}}{#{tex(l["label"])}}" }.join(", ")
  entry(s["label"], "#{cite(s["text"])} #{links}.")
end.join("\n")

under_review = ""
if UR
  lines = ["\\pubgroup{Under Review}", "\\begin{publist}"] +
    UR["items"].each_with_index.flat_map do |u, i|
      p = u["id"] ? moved.find { |m| m["id"] == u["id"] } || pubs.find { |m| m["id"] == u["id"] } : u
      abort "unknown paper id in under_review: #{u["id"]}" unless p
      arxiv = u["id"] && p["venue_full"][/arXiv:\S+/] ? " (#{p["venue_full"][/arXiv:\S+/]})" : ""
      ["\\item[{\\pubkey{U#{UR["items"].size - i}}}] #{p["selected"] ? "\\rep " : ""}#{authors(p)},",
       "``#{tex(p["title"])},''",
       "submitted to \\emph{#{tex(u["venue"])}}#{arxiv}."]
    end + ["\\end{publist}"]
  lines = lines.map { |l| "% " + l }.unshift("% Under Review is switched off (under_review.show in cv_private.yml). Uncomment to show it.") unless UR["show"]
  under_review = lines.join("\n")
end
review_note = UR && UR["show"] ? " #{UR["items"].size} more are under review." : ""

collab = ""
unless FELLOWS.empty?
  ur_items = UR && UR["show"] ? UR["items"] : []
  rows = FELLOWS.map do |f|
    keys = (pubs + moved).select { |p| p["authors"].split(", ").include?(f["name"]) }.map { |p| KEYS[p["id"]] }
    ur_items.each_with_index { |u, i| keys << "U#{ur_items.size - i}" if u["authors"] && u["authors"].split(", ").include?(f["name"]) }
    order = ->(k) { ["J", "C", "P", "U"].index(k[0]) * 1000 - k[1..].to_i }
    keys = keys.uniq.sort_by(&order)
    abort "no joint paper found for #{f["name"]}" if keys.empty?
    "\\collab{#{tex(f["title"] || "Prof.")} #{tex(f["name"])}}{#{tex(f["honor"] || "IEEE Fellow")}}{#{tex(f["affiliation"])}}{#{keys.size > 6 ? keys.first(5).join(", ") + " and #{keys.size - 5} more" : keys.join(", ")}}"
  end
  collab = "\\section{#{PRIV["fellows_heading"] || "Selected Collaborators"}}\n" + rows.join("\n") + "\n"
end
fellow_note = FELLOWS.empty? ? "" : " $^{\\dagger}$\\,IEEE Fellow."

# Sections named in `hide_sections` are written as comments, so they can be switched back on in Overleaf.
honors_section = "\\section{Fellowships and Honors}\n#{honors}"
honors_section = honors_section.lines.map { |l| "%" + l }.join if (PRIV["hide_sections"] || []).include?("Fellowships and Honors")

n      = pubs.size
count  = ->(t) { pubs.count { |p| p["type"] == t } }
first  = pubs.count { |p| p["authors"].start_with?("Hao Shi") }
firstj = pubs.count { |p| p["type"] == "journal" && p["authors"].start_with?("Hao Shi") }

doc = [File.read(File.join(__dir__, "cv_preamble.tex")), <<~'HEAD', <<~BODY].join
  \begin{document}
  \color{ink}

  \begin{minipage}[t]{0.56\textwidth}
  \vspace{0pt}
  {\fontsize{28}{31}\selectfont\bfseries\color{ink} Hao Shi}\\[0.30em]
  {\large\color{navy} Research Scientist, Ph.D.}\\[0.22em]
  {\normalsize Shanda AI Research Tokyo \,$\cdot$\, Tokyo, Japan}
  \end{minipage}
  \hfill
  \begin{minipage}[t]{0.42\textwidth}
  \vspace{0pt}
  \raggedleft
  {\small
  \href{mailto:hshi@ieee.org}{hshi@ieee.org}\\[0.22em]
  \href{https://hshi-speech.github.io}{hshi-speech.github.io}\\[0.22em]
  \href{https://scholar.google.com/citations?user=DclFbLwAAAAJ}{Google Scholar} \,$\cdot$\,
  \href{https://github.com/hshi-speech}{GitHub} \,$\cdot$\,
  \href{https://huggingface.co/hshispeech}{Hugging Face}
  }
  \end{minipage}

  \vspace{0.78em}
  {\color{blue}\rule{0.15\textwidth}{1.0pt}%
  \color{line}\rule{0.85\textwidth}{0.35pt}}

HEAD
  \\section{Research Interests}
  #{tex(prof["statement"])}
  #{tex(prof["statement_goal"])}

  \\section{Education}
  #{edu}

  \\section{Research Appointments}
  #{exp}

  #{collab}
  % Kept in one box so the heading stays with its entries.
  \\par\\vspace{0.85em}\\noindent\\begin{minipage}{\\textwidth}
  \\section{Professional Service}
  #{service}
  \\end{minipage}\\par

  \\section{Mentoring}
  #{mentoring}

  #{honors_section}

  \\section{Open-Source Software and Models}
  #{software}

  \\section{Languages}
  #{tex(prof["languages"])}.

  % Heading, summary and the journal list are kept in one box so the heading never sits alone.
  \\par\\vspace{1.05em}\\noindent\\begin{minipage}{\\textwidth}
  \\section{Publications}
  {\\small #{n} papers: #{count.("journal")} journal articles (#{firstj} as first author in IEEE TASLP), #{count.("conference")} conference papers, and #{count.("preprint")} preprints and technical reports; first author of #{first}.#{review_note} \\rep marks representative work.#{fellow_note}\\par}
  \\small
  \\pubgroup{Journal Articles}
  \\begin{publist}
  #{lists["journal"]}
  \\end{publist}
  \\end{minipage}\\par
  \\small

  \\pubgroup{Conference Papers}
  \\begin{publist}
  #{lists["conference"]}
  \\end{publist}

  \\pubgroup{Preprints and Technical Reports}
  \\begin{publist}
  #{lists["preprint"]}
  \\end{publist}

  #{under_review}

  \\end{document}
BODY

doc = doc.gsub("?,''", "?''")   # a title ending in a question mark takes no comma
File.write(out, doc)
puts "wrote #{out} (#{n} papers)"
