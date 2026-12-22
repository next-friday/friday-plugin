# Atelier

Atelier is a painting plugin from Next Friday for Claude Code and Agent Skills hosts.
It turns photos or scene descriptions into locked plein-air prompts and checks each generated painting against four visual gates.
This release is version 1.0.0.
The license is MIT.

## Install

Install the plugin from the `friday-plugins` marketplace in Claude Code:

```text
/plugin marketplace add next-friday/friday-plugin
/plugin install atelier@friday-plugins
```

Validate and load the plugin from a local checkout:

```sh
claude plugin validate ./plugins/atelier
claude --plugin-dir ./plugins/atelier
```

## Skills

| Command | Purpose |
| --- | --- |
| `/atelier:monet` | Turns a photo or scene description into a Claude Monet oil painting with a locked plein-air prompt and four visual gates. |

## Requirements

`/atelier:monet` needs an image generation tool or MCP server in the active session to render paintings.
When no image generation tool is connected, the skill returns the four motif notes and the filled blueprint prompt.
You can paste that prompt into an external image generator.

## Evals

Run the behavioral eval suite against Claude:

```sh
claude plugin eval ./plugins/atelier --ablation none --max-cost-usd 5
```
