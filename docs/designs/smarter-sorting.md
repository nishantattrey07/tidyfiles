# Smarter sorting

Status: built on `feature/smarter-sorting`, not released. Measurements are at the end.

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
