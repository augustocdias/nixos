"""Coder workspace terminal backend, card workspace checks and the coordinator's workspace tools."""
from .coder import TOOLS, card_guard, provider


def register(ctx):
    ctx.register_terminal_environment_provider(provider())
    ctx.register_hook("pre_tool_call", card_guard)
    if ctx.profile_name == "coordinator":
        for handler, fields, required in TOOLS:
            description = handler.__doc__.strip()
            ctx.register_tool(name=handler.__name__, toolset="workflow", description=description, schema={
                "name": handler.__name__, "description": description,
                "parameters": {"type": "object", "properties": {key: {"type": "string", "description": text}
                                                                for key, text in fields.items()}, "required": required}},
                handler=handler)
