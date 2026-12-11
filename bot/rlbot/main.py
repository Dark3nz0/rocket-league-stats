"""Discord glue: reads the allowed channel, hands text and photos to commands.Bot, sends the replies back."""
import logging
import os

import discord

from . import i18n
from .api import Api
from .commands import MAX_PHOTO, Bot, Store, chunk
from .i18n import t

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
        has_photo = False
        try:
            for a in msg.attachments:
                if (a.content_type or "").startswith("image/"):
                    if a.size > MAX_PHOTO:
                        replies.append(t("photo_too_big"))
                        continue
                    data = await a.read()
                    replies += await asyncio.to_thread(bot.photo, msg.channel.id, msg.author.id, msg.author.display_name, msg.id, a.filename, a.content_type, data, msg.content)
                    has_photo = True
            if msg.content.startswith("!") and not (has_photo and bot.is_photo_caption(msg.content)):
                replies += await asyncio.to_thread(bot.handle, msg.channel.id, msg.author.id, msg.author.display_name, msg.content)
        except Exception:
            log.exception("message failed")
            replies.append(t("internal_error"))
        for r in replies:
            for part in chunk(r):
                await msg.channel.send(part)

    client.run(os.environ["DISCORD_TOKEN"], log_handler=None)


if __name__ == "__main__":
    run()
