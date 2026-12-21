#ifndef RUNNER_JUMP_LIST_H_
#define RUNNER_JUMP_LIST_H_

// Taskbar jump list: tasks that start (or reach the running) Stillwave with a
// launch argument, handled by the same path as a second instance.
// Returns false when the shell refused. Safe to call again; it rebuilds.
bool BuildJumpList();

// Removes the tasks again (the jump list falls back to the system default).
void ClearJumpList();

#endif  // RUNNER_JUMP_LIST_H_
