-- Fixed names of the Rocket League bots (Q17). A player created with one of these names becomes a bot automatically.
-- Players that already carry one of these names (the ETL created them as bots) are flagged as bots too.
INSERT INTO known_bot_names (name) VALUES
 ('Armstrong'), ('Bandit'), ('Beast'), ('Boomer'), ('Buzz'), ('Casper'), ('Caveman'), ('C-Block'), ('Centice'),
 ('Chipper'), ('Cougar'), ('Dude'), ('Foamer'), ('Fury'), ('Gerwin'), ('Goose'), ('Heater'), ('Hollywood'),
 ('Hound'), ('Iceman'), ('Imp'), ('Jester'), ('Junker'), ('Khan'), ('Marley'), ('Maverick'), ('Merlin'),
 ('Middy'), ('Mountain'), ('Myrtle'), ('Outlaw'), ('Poncho'), ('Rainmaker'), ('Raja'), ('Rex'), ('Roundhouse'),
 ('Sabretooth'), ('Saltie'), ('Samara'), ('Scout'), ('Shepard'), ('Slider'), ('Squall'), ('Sticks'), ('Stinger'),
 ('Storm'), ('Sultan'), ('Sundown'), ('Swabbie'), ('Tex'), ('Tusk'), ('Viper'), ('Wolfman'), ('Yuri'),
 ('Bot')
ON CONFLICT DO NOTHING;

UPDATE players SET is_bot = TRUE
WHERE NOT is_bot AND lower(name) IN (SELECT lower(name) FROM known_bot_names);
