import { classify } from @systemOneModule@;
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
  pi.registerProvider("spark-clef", {
    baseUrl: @baseUrl@,
    apiKey: "local",
    models: [{
      type: "classifier",
      id: "clef-flash",
      name: "Clef Flash",
      api: "typesafe-system-one",
      input: ["text"],
      cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
      contextWindow: 4096,
    }],
    classifiers: { "typesafe-system-one": { classify } },
  });

  pi.on("session_start", () => {
    const active = pi.getActiveTools();
    if (active.length > 0 && !active.includes("codemode")) {
      pi.setActiveTools([...active, "codemode"]);
    }
  });
}
