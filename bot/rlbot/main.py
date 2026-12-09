"""Discord glue: reads the allowed channel, hands text and photos to commands.Bot, sends the replies back."""
import logging
import os

import discord

from . import i18n
from .api import Api
from .commands import Bot, Store

log = logging.getLogger("rlbot")


def build():
    i18n.set_lang(os.environ.get("BOT_LANG", "es"))
    api = Api(os.environ.get("API_BASE", "http://backend:8080"), os.environ["APP_SERVICE_TOKEN"], os.environ["APP_READONLY_TOKEN"])
    whitelist = [x for x in os.environ.get("DISCORD_ALLOWED_USERS", "").replace(" ", "").split(",") if x]
    return Bot(api, whitelist, Store(os.environ.get("BOT_STATE", "/data/state.json")))


def run():
    logging.basicConfig(level=logging.INFO)
    bot = build()
    channel_id = int(os.environ["DISCORD_CHANNEL_ID"])
    intents = discord.Intents.default()
    intents.message_content = True
    client = discord.Client(intents=intents)

    @client.event
    async def on_ready():
        log.info("connected as %s, listening in channel %s", client.user, channel_id)

    @client.event
    async def on_message(msg):
        if msg.author.bot or msg.channel.id != channel_id:
            return
        import asyncio
        replies = []
        for a in msg.attachments:
            if (a.content_type or "").startswith("image/"):
                data = await a.read()
                replies += await asyncio.to_thread(bot.photo, msg.channel.id, msg.author.id, msg.author.display_name, msg.id, a.filename, a.content_type, data)
        if msg.content.startswith("!"):
            replies += await asyncio.to_thread(bot.handle, msg.channel.id, msg.author.id, msg.author.display_name, msg.content)
        for r in replies:
            await msg.channel.send(r[:1900])

    client.run(os.environ["DISCORD_TOKEN"], log_handler=None)


if __name__ == "__main__":
    run()
