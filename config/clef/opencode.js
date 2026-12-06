import { Model, Plugin, Provider } from "@opencode/plugin"

const providerID = Provider.ID.make("spark-clef")
const modelID = Model.ID.make("clef-flash")
const model = { providerID, id: modelID }

const text = { type: "string" }
const question = (type, properties, required = []) => ({
  type: "object",
  properties: { type: { const: type }, name: text, instructions: text, ...properties },
  required: ["type", "name", "instructions", ...required],
  additionalProperties: false,
})
const rows = (field, value) => ({
  type: "array",
  minItems: 1,
  items: {
    type: "object",
    properties: { [field]: value, description: text },
    required: [field],
    additionalProperties: false,
  },
})

export default Plugin.define({
  id: "dotfiles.spark-clef",
  async setup(ctx) {
    await ctx.provider.transform((editor) => {
      editor.add({
        info: {
          ...Provider.Info.empty(providerID),
          name: "Spark Clef",
          activation: "enabled",
          package: "@opencode/ai/providers/openai-compatible",
          settings: { baseURL: "http://127.0.0.1:18000/clef-flash/v1" },
        },
        models: [{
          ...Model.Info.default(providerID, modelID),
          name: "Clef Flash",
          type: "decision",
          package: "@opencode/ai/providers/openai-compatible/decisions",
        }],
      })
    })

    await ctx.tool.transform((editor) => {
      editor.namespace({ name: "clef", description: "Local decisions on Spark" })
      editor.add({
        name: "evaluate",
        description: "Ask Clef typed questions about JSON state. Returns decisions with probabilities.",
        input: {
          type: "object",
          properties: {
            state: { description: "JSON state to evaluate" },
            questions: {
              type: "array",
              minItems: 1,
              items: { oneOf: [
                question("predicate", {
                  criteria: {
                    type: "object",
                    properties: { true: text, false: text },
                    additionalProperties: false,
                  },
                }),
                question("choice", { choices: rows("value", { type: ["string", "boolean"] }) }, ["choices"]),
                question("score", { levels: rows("label", text) }, ["levels"]),
              ] },
            },
          },
          required: ["state", "questions"],
          additionalProperties: false,
        },
        options: { namespace: "clef", codemode: true },
        async execute({ state, questions }) {
          const result = await ctx.experimental.generate.decisions({
            model,
            input: [typeof state === "string" ? { type: "text", text: state } : { type: "json", value: state }],
            questions,
          })
          return { content: JSON.stringify(result) }
        },
      })
    })
  },
})
