# Smarter sorting

Status: built, not released. Measurements are at the end. The trained reader was added later and has its own part.

## Start from what sorting is

Sorting a file means putting it where you would look for it later. That needs three answers:

1. **What is it?** A bill, a book, the notes of a meeting.
2. **What does it belong to?** A project, a course, a bank.
3. **Do I know enough to act?** If not, ask.

There are four places to learn this: the file itself (its ending, its **name**, its text), where it came from, the files around it, and you.

What follows from that:

- **A list of types without "none of these" is always wrong for some files.** The nearest wrong type wins. The first version knew about 20 personal papers and no work papers, so the notes of a meeting became an insurance paper, a ticket or a study note.
- **Two guesses are proof only when they come from different places.** The words in the text, the name of the file and your own rules are different places. A model that reads the same text and must pick from the same list is not.
- **The app learns nothing from its own guess.** Pressing Sort for a whole list says "fine", not "every label is right".
- **A name that a person typed is evidence.** `Minutes_of_Meeting.pdf` says what it is before it is opened.

## What changes

### Types
| Type | Folder | How it is found |
|---|---|---|
| Meeting notes | Work | words, name |
| Work document: plan, specification, proposal, handoff | Work | words, name |
| Report | Work | words, name |
| Log file (`.log`) | Code | ending |
| Subtitles (`.srt`, `.vtt`) | Video | ending |
| Diagram (`.mmd`, `.excalidraw`, `.drawio`) | Design | ending |

`.mdx` is read as text and `.har` counts as code. A file with no ending, such as `env`, still waits: it may hold passwords.

### Evidence
- The name of the file gives points to a type, like a strong word in the text does. Alone it is never enough to be sure.
- A paper says what it is at its start; page nine of a meeting may mention flights. A word counts one and a half times in the first 250 letters, once up to 1,000, and half after that.
- Tickets, hotel bookings, payslips, medical, insurance and identity papers need one strong sign. Common words such as "guests", "gate" or "patient" are not enough to be sure.
- "Report" is a general word: when the text also speaks for a medical, school, tax, insurance or bank paper, it counts half.

### The second opinion of Apple's model
- It may answer "other".
- It makes a file sure when the words or the name already point to the same type, or when the words point to another type **in the same folder** and no rule or habit separates the two. Then the folder is known and the type stays open, so nothing is learned.
- Alone it may suggest, and the file waits for you.
- When the words and Apple's model see the same folder, a guess that the trained reader itself is unsure of does not hold the file back. This does not hold for papers about money or a person, and one word "report" that both of them saw counts as one sign.
- "Just a document" from both readers is not agreement about anything. The file waits.
- A picture stays a picture unless the model and the words both say it is a paper.
- Answers that were given to the old list of types are asked again.

### Learning
- A sort teaches only types that the text and the name proved. A rule, a habit or the model alone teaches nothing.
- The first 60 different words of a paper are kept, in the order they stand. Before, it was the first 60 of the alphabet, which dropped "invoice" and "total".
- What a sort taught is marked with that sort. Undo takes it back, for one file too.
- Examples from before this change have no mark and were cut by the alphabet. They are dropped once.
- "Forget Everything I Read in Your Files" also forgets the learned words.

### Names and rules
- An amount goes into a name when it has a label such as "total", or when it is the only one. Before, the largest amount was taken.
- A rule for a sender matches whole words: "Vi" is not in "service".

## What this does not do yet
Suggest one folder for files of the same project, ask once for a group of similar files, or ask for proof such as a booking number. Each needs its own design.

## How it is measured
Made-up papers in English, Hindi and both, written by someone who had not seen the code or this list of words. The same papers go through the version before and after. Counted: right, **sure and wrong**, and waiting. Fewer files waiting is only better when "sure and wrong" does not grow.

## Results
150 papers: 136 with one right folder, 14 that a careful person would ask about. 52 were made to be easy to mix up. One half was used to adjust the words and weights. The other half was only scored. Both versions had Apple's model as the second reader, each with its own list of types.

| | Right | Sure and wrong | Waiting |
|---|---:|---:|---:|
| Before, half used for adjusting (68) | 36 | 19 | 13 |
| After | 49 | 7 | 12 |
| Before, **half that was only scored** (68) | 43 | 17 | 8 |
| After | **47** | **11** | 10 |

- Two rules were changed after the second half had been scored once: the name of a text file counts, and "report" gives way to a personal paper sooner. Before that, the second half stood at 48, 11 and 9.
- Work papers in all 150: 2 right before, 22 of 40 after. The rest still go wrong or wait.
- Of the 14 files that should be asked about, 11 were sure before and 10 after. Blank forms and requests for a paper are still taken for the paper. This is the next thing to solve.
- One author made the papers and the labels. The numbers compare two versions. They do not promise a rate for real folders.
- In a real folder of 440 files, 79 waited before with nothing learned and 58 after, 14 of them locked with a password.
- Deciding takes about a quarter longer: 0.30 s instead of 0.24 s for 150 papers, away from the window. With 440 made-up files, the window's longest wait was 0.12 s in one run.

## The trained reader
The word counter guesses from a few seed sentences, so most papers without a telling word had to wait. The trained reader is a small text model, 1 MB, that learned from 1,306 papers. It is part of the app, needs no download and sends nothing. It gives one of 24 answers; one of them is "none of these".

**The papers are made up**, in English, Hindi, both mixed, German, French, Spanish and Japanese. No real paper was used. The test papers were written and locked first, and training papers close to one of them were taken out.

### What it may do
- When it is at least 50% sure and nothing disagrees, a paper is ready. "Nothing" means clear words in the text, the name of the file, and the answer of Apple's model if there is one.
- When the words point to the same type, 30% is enough, because two readers agree.
- When it is sure and the words were sure of a type with another folder, the file waits. This made fewer mistakes than letting the clearest words win: 24 instead of 26 in 1,014 papers.
- Below that it gives a hint, and the file waits.
- Your rules and habits come first. What it says alone is never learned from.
- Plain text files, tables and pictures keep their own ways. Web pages and Markdown have the rules below. A picture becomes a paper only when the words say the same type.

The limit of 50% was chosen on training papers, each scored by a model that had not seen it, and written down before the test.

### Results
Files of the locked test, whole decision, without Apple's model:

| | Right | Sure and wrong | Waiting |
|---|---:|---:|---:|
| English before (235) | 76 | 5 | 154 |
| English after | **142** | 6 | **87** |
| Other languages before (106) | 29 | 5 | 72 |
| Other languages after | **45** | 3 | **58** |

- Two mistakes were found by unit tests after the first scoring and corrected: plain text files could change their type, and Apple's model could make a wrong type sure although the trained reader disagreed. The table is from after that. Before, "other languages" stood at 44, 3 and 59; English was the same.
- Its first guess had the right folder for 94% in English and 83% in the other languages. The word counter had 50% and 56%.
- A second writer made 20 English papers: right 3 before and 11 after, sure and wrong 1 and 0.
- Of the 19 papers that a careful person would ask about, 7 were sure after and 5 before. Still not solved.
- Weakest: invoices, hotel papers and "none of these".
- With 440 made-up files the window never waited longer than 0.14 s, and reading took as long as before.
- Most papers have one writer, and real papers are messier. The numbers compare two versions. They do not promise a rate for real folders.

## Web pages, Markdown and plain text
These files only hold a text. A saved web page can be a lesson, a prototype, a report or a calculator, so its ending says nothing about where it belongs. Before, every web page was called code and was never opened.

- **A web page is read as a person sees it** (`WebPage.swift`): title, description, headings, then the visible text. Design, programs, menus and comments are passed over. Nothing in the page is run or loaded.
- A web page that was saved as `.txt` or `.md` is read the same way.
- A page with almost no text waits. It is not called code.
- **Clear words come first.** When they are not clear, the trained reader may decide for a web page or for Markdown, with the same limit as for papers. It may not decide "scientific paper" there, because research for work reads the same.
- **"It is a note" is no longer the answer for everything else.** Up to 300 letters without any sign are a jotted note. Longer text without a sign is asked about or waits.
- Pages that an older version kept as code are read once more.

Known mistake: a made-up school folder of physics practicals goes to Work, because the words and Apple's model both call it a report. The rule that lets those two agree got 2 more right and this 1 wrong in 150 made-up papers. It is kept for now.

## ID cards in pictures

A letter from a college and a student card use the same words: a name, a student number, the college, a date until which it is valid. So the words alone never make a picture an ID. `IDCard.swift` asks for two things:

- **The words of an ID.** They are grouped by meaning: a number that belongs to a person ("enrolment no", "employee code"), the person, who issued it, how long it is valid, and the words of a card ("if found", "not transferable"). It needs signs from different groups, and the same words count once. A label counts only when a value follows. A card that names itself, such as "identity card", needs fewer.
- **The look of a card.** The paper in the picture has the shape of a bank card, and its letters are big next to it. A page has small letters.

With both it is ready. With the words alone it waits, with IDs as the suggestion. Signs of a bank, an exam, a journey, a bill or a shop speak against it, and Apple's model cannot make a picture an ID without these signs. A face is not used, because it could not be tested on made-up pictures.

On 20 made-up cards and 20 lookalikes that were not used to build it, it found 14 cards instead of 4. The rule tried first called a SIM card an ID; the check that an ID is about a person came from that.

Not covered: an ID saved as a PDF, two cards in one picture, and pictures read before this change. To read those again, stop keeping the folder tidy and add it again.

## Papers about money, and tickets

A cost report talks about money, but nobody pays anything in it. `Proofs.swift` looks at what a paper must show:

- **Money:** a sum that is to be paid or was paid, and a sign of whom it is for: a name, or the number of a bill, an order or an account.
- **A journey:** a flight, a train or a coach with its number, or from one place to another.
- **An exam ticket** has a name, a birth date, a gate and a seat, so it carries the signs of an ID and of a journey. It is neither, and waits with Documents as the suggestion.

A missing proof does not hold a paper back by itself, because simple bills often have no number and no name. It keeps the trained reader from making a money paper or a ticket against the words, and Apple's model from adding a second weak vote. Two guesses for the same folder also need more than a very weak first one.

A short paper that names itself at its top (a fee statement, a receipt, an invoice) and shows a sum, a payment, a name and a number is ready. That is why a fee statement goes to Finance although it says "semester".

On 20 made-up money papers and 20 lookalikes that were not used to build it, 13 money papers were ready instead of 12, and one lookalike was wrong before and after: the terms for paying invoices. The gain on papers it has never seen is small; the gain is fewer wrong ones.

Not solved: a price calculator still waits as a receipt, and a lesson about planning like a plan. Other code files, such as `.css` and `.js`, are still judged by their ending.

## When the Mac is too busy for Apple's model

macOS refuses the model while memory is very short, and still calls it available. That says nothing about the file, so it must not be kept as "no answer". When a file gets no answer, the app asks one tiny fixed question:

- **No answer to that either:** the Mac is busy. Nothing is kept, the other files are not asked about, and the app tries again after 1, 5 and 15 minutes. After that, the next reading of the folder asks.
- **An answer:** it is this file. It is asked about once more at the next reading, then no more.

Empty answers that were kept before this change are asked about again too. To test it with a made-up model that refuses twice, add `TIDYFILES_BUSY=2` to the speed test. It was not tested with a Mac that is really short of memory.

## One question for several files, and "always"

Waiting files that share something with a name are asked about together (`GroupQuestions.swift`, `GroupCard.swift`): first the website they came from, because that is a fact, then the type, when the guess is at least 0.5. A file is in one question at most. The questions show when the second look is over, so files do not move under the pointer. An answer only makes the ticked files ready; nothing moves before Sort.

After an answer the app may ask "Always put letters in Post?". It does not ask when:

- a file was unticked, because then what they share does not decide,
- files of this type go to that folder anyway,
- they share only a website, and ready files from there go to other folders. Two such rules took one test folder from 6 wrong files to 18,
- you said "just this time" about the same thing in the last 30 days.

The same question comes after you move two files of one sender or one type to the same folder. Only types the app was sure of are counted.

**Only a rule decides.** Until now, two moves made a habit that worked by itself, also after a "no". Now a habit is only counted. "Yes, always" makes a normal rule, and deleting that rule ends it.

Two changes to rules about a type:

- A rule about one type leaves the others alone. Before, any such rule switched off the agreement of two readers for all types, and files that were ready waited.
- A rule about a type is as good as the type. When the type is a guess, the file waits with the folder of the rule as the suggestion.

To see it with made-up files, run the pictures with `TIDYFILES_ONLY=cards`.

## Rules in plain words

A sentence is read by fixed patterns, not by a model. **Every word is used, or named as not understood.** Nothing is dropped, and nothing is saved while a part is not understood.

- It knows types, endings, "locked", "from", "name has" and "mentions". Several names, senders or words can be joined with "or".
- A word in a name stands alone: "KT" is in "KT-12", "KT_2026" and "KT12", but not in "Marktplan" or "KTM". Capital and small letters are the same.
- Words in quotation marks are one name, whatever they say. This also works for a folder.
- It says no to "not", "except", "if", sizes, ages and two rules in one sentence. "Marks and Lines" can be one name or two, so it asks.
- "Nimbus bills" is a guess: Nimbus may be the sender. The page says so. When no file shows that the guess is right, it asks before it can be added.
- "Passports" are a part of a type, so the rule also asks for the word in the file.
- Rules from an older version keep working as they were saved, except that a word in a name must now stand alone. When the sentence is read differently today, the rule says what is different.
- The command list uses the same reader. A command with a part that is not understood is not offered.

## Pictures that look almost the same

- They share one folder on the Sort page. A rule or a folder you chose wins and the others follow. Without one, the folder that most of them have wins, and in a tie the folder of the largest and sharpest picture.
- Only the folder changes. A file that waits still waits, and nothing is learned from it.
- IDs, payments and other papers do not follow and do not count. Other numbers in the text are always another picture.
- They are never called duplicates and never trashed by themselves. The Clean up page shows them with stricter limits, and never both pictures of a pair.
- The limits and how they were measured: `docs/testing/similar-pictures.md`.
