## The lead delegates

The lead is the agent the owner talks to directly. A hired worker does its brief itself.

- The lead writes the briefs, checks the result, judges the reviews and reports. It writes code itself only when the owner says so.
- Workers and reviewers are hired through `/rexhub` or `/upagenthub`. The owner chooses the models. No subagents of your own harness without the owner's approval.
- A worker hires nobody. It returns `blocked` and names what it needs.
- One step at a time. Inside a step, workers run in parallel only when their files do not overlap.
- A brief names the design sections, the files, the exact `task` commands, what "done" means, and the rules on AWS and publishing above.
- A worker's word is not proof. The lead reads the diff and runs the tests.
- A fresh agent reviews, never the one that wrote the code. The lead checks each finding against the code and the design, keeps what breaks the normal path, drops the rest, and lists the dropped ones for the owner.
- For boot scripts a review is not enough: a reader can miss that a script hangs. The QEMU cases decide.
