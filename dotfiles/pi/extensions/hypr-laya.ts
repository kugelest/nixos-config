import { execFile } from "node:child_process";
import { promisify } from "node:util";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const execFileAsync = promisify(execFile);

const LAYA_URL = process.env.PI_LAYA_URL ?? "http://127.0.0.1:8179/v1/systemone";
const LAYA_MODEL = process.env.PI_LAYA_MODEL ?? "laya";
const TIMEOUT_MS = 1000;

type ChoiceAnswer = {
  type: "choice";
  choice?: string;
  probabilities?: Record<string, number>;
  confidence?: number;
};

type NoulAnswer = {
  type: "noul";
  noul?: number;
};

type SystemOneResponse = {
  answers?: Record<string, ChoiceAnswer | NoulAnswer>;
};

const CATEGORY_QUESTION = {
  type: "choice",
  instructions: "Classify this user message.",
  criteria: {
    workspace: "Direct command to switch or open a numbered workspace (1 to 10).",
    window_state: "Direct command to toggle floating or fullscreen/maximize on the current window.",
    window_focus: "Direct command to move window focus left, right, up, or down.",
    coding_or_chat:
      "Anything else: coding, editing files, git, shell commands, questions, explanations, CSS, or chatting.",
  },
};

const DIRECT_CMD_QUESTION = {
  type: "noul",
  instructions:
    "Is this a direct imperative command to immediately control the desktop right now, rather than a question, explanation, or file-editing request?",
};

const WORKSPACE_CRITERIA = Object.fromEntries(
  Array.from({ length: 10 }, (_, i) => [String(i + 1), `Switch to workspace ${i + 1}.`]),
);

const WINDOW_STATE_ACTIONS: Record<string, { criteria: string; label: string; dispatch: string }> = {
  toggle_float: {
    criteria: "Make the window floating or tiled (toggle float).",
    label: "toggle float",
    dispatch: 'hl.dsp.window.float({ action = "toggle" })',
  },
  fullscreen: {
    criteria: "Make the window fullscreen or maximized.",
    label: "toggle fullscreen",
    dispatch: 'hl.dsp.window.fullscreen({ mode = "maximized" })',
  },
};

const FOCUS_DIRECTIONS: Record<string, string> = {
  left: "Move window focus to the left.",
  right: "Move window focus to the right.",
  up: "Move window focus up.",
  down: "Move window focus down.",
};

async function queryLaya(
  state: string,
  questions: Record<string, unknown>,
): Promise<SystemOneResponse | null> {
  const res = await fetch(LAYA_URL, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ model: LAYA_MODEL, state, questions }),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  if (!res.ok) return null;
  return (await res.json()) as SystemOneResponse;
}

async function resolveAction(
  text: string,
  category: string,
): Promise<{ label: string; dispatch: string; prob: number } | null> {
  if (category === "workspace") {
    const res = await queryLaya(text, {
      ws: {
        type: "choice",
        instructions: "Which workspace number is requested?",
        criteria: WORKSPACE_CRITERIA,
      },
    });
    const ans = res?.answers?.ws as ChoiceAnswer | undefined;
    const ws = ans?.choice;
    const prob = ws ? (ans?.probabilities?.[ws] ?? 0) : 0;
    if (!ws || !/^(?:[1-9]|10)$/.test(ws) || prob < 0.55) return null;
    return {
      label: `workspace ${ws}`,
      dispatch: `hl.dsp.focus({ workspace = ${ws} })`,
      prob,
    };
  }

  if (category === "window_state") {
    const res = await queryLaya(text, {
      win: {
        type: "choice",
        instructions: "Which window action is requested?",
        criteria: Object.fromEntries(
          Object.entries(WINDOW_STATE_ACTIONS).map(([k, v]) => [k, v.criteria]),
        ),
      },
    });
    const ans = res?.answers?.win as ChoiceAnswer | undefined;
    const key = ans?.choice;
    const prob = key ? (ans?.probabilities?.[key] ?? 0) : 0;
    const action = key ? WINDOW_STATE_ACTIONS[key] : undefined;
    if (!action || prob < 0.55) return null;
    return { label: action.label, dispatch: action.dispatch, prob };
  }

  if (category === "window_focus") {
    const res = await queryLaya(text, {
      dir: {
        type: "choice",
        instructions: "Which focus direction is requested?",
        criteria: FOCUS_DIRECTIONS,
      },
    });
    const ans = res?.answers?.dir as ChoiceAnswer | undefined;
    const dir = ans?.choice;
    const prob = dir ? (ans?.probabilities?.[dir] ?? 0) : 0;
    if (!dir || !(dir in FOCUS_DIRECTIONS) || prob < 0.55) return null;
    return {
      label: `focus ${dir}`,
      dispatch: `hl.dsp.focus({ direction = "${dir}" })`,
      prob,
    };
  }

  return null;
}

export default function (pi: ExtensionAPI) {
  pi.on("input", async (event, ctx) => {
    const isNoopModel = ctx.model?.provider === "noop";
    const unhandled = (): { action: "handled" | "continue" } => {
      if (!isNoopModel) return { action: "continue" };
      if (event.source === "interactive" && ctx.hasUI) {
        ctx.ui.notify("Ignored (Laya-only mode; no LLM configured)", "info");
      }
      return { action: "handled" };
    };

    if (
      (event.source !== "interactive" && event.source !== "rpc") ||
      event.streamingBehavior
    ) {
      return { action: "continue" };
    }

    const text = event.text.trim();
    if (!text) return { action: "continue" };
    if (text.startsWith("/") || text.startsWith("!")) {
      return event.source === "interactive" ? { action: "continue" } : unhandled();
    }

    if (!process.env.HYPRLAND_INSTANCE_SIGNATURE) return unhandled();

    if (text.length > 120 || text.includes("\n") || text.endsWith("?")) {
      return unhandled();
    }

    try {
      const gate = await queryLaya(text, {
        category: CATEGORY_QUESTION,
        is_direct_cmd: DIRECT_CMD_QUESTION,
      });
      if (!gate?.answers) return unhandled();

      const cat = gate.answers.category as ChoiceAnswer | undefined;
      const direct = gate.answers.is_direct_cmd as NoulAnswer | undefined;
      const category = cat?.choice;
      const catProb = category ? (cat?.probabilities?.[category] ?? 0) : 0;
      const otherProb = cat?.probabilities?.coding_or_chat ?? 1;
      const directProb = direct?.noul ?? 0;

      if (
        !category ||
        category === "coding_or_chat" ||
        catProb < 0.4 ||
        otherProb > 0.2 ||
        directProb < 0.5
      ) {
        return unhandled();
      }

      const resolved = await resolveAction(text, category);
      if (!resolved) return unhandled();

      await execFileAsync("hyprctl", ["dispatch", resolved.dispatch]);
      if (ctx.hasUI) {
        ctx.ui.notify(
          `Hyprland: ${resolved.label} (${Math.round(resolved.prob * 100)}%)`,
          "info",
        );
      }
      return { action: "handled" };
    } catch {
      return unhandled();
    }
  });
}
