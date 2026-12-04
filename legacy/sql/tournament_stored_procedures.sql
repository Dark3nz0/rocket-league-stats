



CREATE procedure [dbo].[best]
 @fecha datetime 
as begin


declare @id1 int,
 @id2 int,
  @id3 int

/*select  top 1 @id1 = PlayerId from Player
where MatchDate = @fecha
and Win = 1
group by PlayerId
order by count(Win) desc*/

select top 1 @id1 = PlayerId from Player
where MatchDate = @fecha
and MVP = 1
and PlayerId in (select PlayerId from Player
where MatchDate = @fecha
and Win = 1 
group by PlayerId
having count(Win) = (
select top 1 count(Win) from Player
where MatchDate = @fecha
and Win = 1 
group by PlayerId
order by  count(Win) desc))
group by PlayerId
order by count(Win) desc



select top 1 @id2 =PlayerId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate = @fecha
and p.Win = 1
and t.TeamId in (select distinct t2.TeamId from Player p2 
			inner join Team t2 on t2.Id = p2.TeamId where PlayerId = @id1 )
and p.PlayerId != @id1
group by p.PlayerId
order by count(p.Win) desc


select top 1 @id3 =PlayerId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate = @fecha
and p.Win = 1
and t.TeamId in (select t.TeamId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate =@fecha
and p.Win = 1
and t.TeamId in (select distinct t2.TeamId from Player p2 
			inner join Team t2 on t2.Id = p2.TeamId where PlayerId = @id1 )
and p.PlayerId = @id2)
and p.PlayerId not in ( @id1,@id2)
group by p.PlayerId
order by count(p.Win) desc


select Name as Mejor from  PlayerCat
where Id = @id1

select Name  as Dupla from PlayerCat
where Id in (@id1,@id2)

select Name as Tercia from PlayerCat
where Id in (@id1,@id2, @id3)



end

GO
-- ===== best2
CREATE PROCEDURE dbo.best2
(
    @fecha DATE
)
AS
BEGIN

    SET NOCOUNT ON;

    DECLARE
        @id1 INT,
        @id2 INT,
        @id3 INT,
        @teamId INT;

    ;WITH PlayerStats AS
    (
        SELECT
            PlayerId,
            SUM(CASE WHEN Win = 1 THEN 1 ELSE 0 END) AS Wins,
            SUM(CASE WHEN MVP = 1 THEN 1 ELSE 0 END) AS MVPs
        FROM Player
        WHERE MatchDate = @fecha
        GROUP BY PlayerId
    )
    SELECT TOP (1)
        @id1 = PlayerId
    FROM PlayerStats
    WHERE MVPs > 0
    ORDER BY
        Wins DESC,
        MVPs DESC,
        PlayerId;

    SELECT TOP (1)
        @teamId = t.TeamId
    FROM Player p
    INNER JOIN Team t
        ON t.Id = p.TeamId
    WHERE p.PlayerId = @id1
      AND p.MatchDate = @fecha;

    ;WITH TeamPlayers AS
    (
        SELECT
            p.PlayerId,
            SUM(CASE WHEN p.Win = 1 THEN 1 ELSE 0 END) AS Wins
        FROM Player p
        INNER JOIN Team t
            ON t.Id = p.TeamId
        WHERE p.MatchDate = @fecha
          AND t.TeamId = @teamId
          AND p.PlayerId <> @id1
        GROUP BY p.PlayerId
    )
    SELECT TOP (1)
        @id2 = PlayerId
    FROM TeamPlayers
    ORDER BY Wins DESC, PlayerId;

    ;WITH TeamPlayers AS
    (
        SELECT
            p.PlayerId,
            SUM(CASE WHEN p.Win = 1 THEN 1 ELSE 0 END) AS Wins
        FROM Player p
        INNER JOIN Team t
            ON t.Id = p.TeamId
        WHERE p.MatchDate = @fecha
          AND t.TeamId = @teamId
          AND p.PlayerId NOT IN (@id1,@id2)
        GROUP BY p.PlayerId
    )
    SELECT TOP (1)
        @id3 = PlayerId
    FROM TeamPlayers
    ORDER BY Wins DESC, PlayerId;

    SELECT
        Name AS Mejor
    FROM PlayerCat
    WHERE Id = @id1;

    SELECT
        Name AS Dupla
    FROM PlayerCat
    WHERE Id = @id2;

    SELECT
        Name AS Tercia
    FROM PlayerCat
    WHERE Id = @id3;

END

GO
-- ===== bestwortsdetal

CREATE procedure [dbo].[bestwortsdetal]
as begin 
declare
 @fecha datetime-- = '20261008'
 
create table #tmpresults
(

	nombre varchar(15),
	victorias int,
	derrotas int,
	goles int,
	mvp int,
	roscas int,
	asistencias int,
	salvadas int,
	autogoles int

)

Create table  #berrince
(
Fecha date,
Mejor varchar(15),
PosM int,
Dupla varchar(15),
PosD int,
Tercia varchar(15),
PosT int,
Peor varchar(15),
PosP int,
DuplaP varchar(15),
PosDP int,
TerciaP varchar(15),
PosTP int
)

create table #otra
(
number int,
nombre varchar(15)
)

	DECLARE	@base VARCHAR(10),
	@nombre varchar(15),
	@victorias int,
	@derrotas int,
	@goles int,
	@mvp int,
	@roscas int,
	@jugador int,
	@asistencias int,
	@salvadas int,
	@autogoles int,
	@i int = 1
			
 declare fechas CURSOR FOR 

select ChampionshipDate from Champions 
where ChampionshipDate > '20251231'

order by ChampionshipDate desc

OPEN	fechas  
FETCH	NEXT FROM fechas  
INTO	@fecha  

WHILE @@FETCH_STATUS = 0  
BEGIN  

	DECLARE jugadores CURSOR FOR  

	select Id from PlayerCat


    OPEN	jugadores  
    FETCH	NEXT FROM jugadores  
    INTO	@jugador  
        
    WHILE @@FETCH_STATUS = 0  
    BEGIN  
			select @nombre = Name from PlayerCat
			where Id = @jugador

	
		select @victorias = count(Win) from player p
		where p.MatchDate = @fecha
		and p.Win = 1
		and p.PlayerId = @jugador

		select @derrotas = count(Loss) from player p
		where p.MatchDate = @fecha
		and p.Loss = 1
		and p.PlayerId = @jugador

		select @roscas = count(Donuts) from player p
		where p.MatchDate = @fecha
		and p.Donuts = 1
		and p.PlayerId = @jugador

		select @mvp = count(Mvp) from player p
		where p.MatchDate = @fecha
		and p.Mvp = 1
		and p.PlayerId = @jugador

		select @goles = sum(Goals) from player p
		where p.MatchDate = @fecha
		and p.PlayerId = @jugador

		select @asistencias = sum(Assists) from player p
		where p.MatchDate = @fecha
		and p.PlayerId = @jugador

		select @salvadas = sum(Saves) from player p
		where p.MatchDate = @fecha
		and p.PlayerId = @jugador

		select @autogoles = sum(Autogoals) from player p
		where p.MatchDate = @fecha
		and p.PlayerId = @jugador


		insert into #tmpresults
		values (@nombre ,	@victorias ,	@derrotas ,	@goles ,	@mvp ,	@roscas,@asistencias ,@salvadas,@autogoles)
		
  
		
			FETCH NEXT FROM jugadores
			INTO	@jugador
	
			   		 
    END  
        
    CLOSE jugadores
	DEALLOCATE jugadores



insert into #otra
select 
ROW_NUMBER() OVER (ORDER BY victorias desc,mvp desc) AS number,

nombre
 from #tmpresults
where victorias >0 or derrotas >0
order by victorias desc,mvp desc






declare @id1 int,
 @id2 int,
  @id3 int

select top 1 @id1 = PlayerId from Player
where MatchDate = @fecha
and MVP = 1
and PlayerId in (select PlayerId from Player
where MatchDate = @fecha
and Win = 1 
group by PlayerId
having count(Win) = (
select top 1 count(Win) from Player
where MatchDate = @fecha
and Win = 1 
group by PlayerId
order by  count(Win) desc))
group by PlayerId
order by count(Win) desc



select top 1 @id2 =PlayerId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate = @fecha
and p.Win = 1
and t.TeamId in (select distinct t2.TeamId from Player p2 
			inner join Team t2 on t2.Id = p2.TeamId where PlayerId = @id1 )
and p.PlayerId != @id1
group by p.PlayerId
order by count(p.Win) desc


select top 1 @id3 =PlayerId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate = @fecha
and p.Win = 1
and t.TeamId in (select t.TeamId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate =@fecha
and p.Win = 1
and t.TeamId in (select distinct t2.TeamId from Player p2 
			inner join Team t2 on t2.Id = p2.TeamId where PlayerId = @id1 )
and p.PlayerId = @id2)
and p.PlayerId not in ( @id1,@id2)
group by p.PlayerId
order by count(p.Win) desc



declare @idp1 int,
 @idp2 int,
  @idp3 int



select top 1 @idp1 = PlayerId from Player
where MatchDate = @fecha
and Donuts = 1
and PlayerId in (select PlayerId from Player
where MatchDate = @fecha
and Loss = 1 
group by PlayerId
having count(Loss) = (
select top 1 count(Loss) from Player
where MatchDate = @fecha
and Loss = 1 
group by PlayerId
order by  count(Loss) desc))
group by PlayerId
order by count(Loss) desc


select top 1 @idp2 =PlayerId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate = @fecha
and p.Loss = 1
and t.TeamId in (select distinct t2.TeamId from Player p2 
			inner join Team t2 on t2.Id = p2.TeamId where PlayerId = @idp1 )
and p.PlayerId != @idp1
group by p.PlayerId
order by count(p.Loss) desc


select top 1 @idp3 =PlayerId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate = @fecha
and p.Donuts = 1
and p.Loss = 1
and t.TeamId in (select t.TeamId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate =@fecha
and p.Loss = 1
and t.TeamId in (select distinct t2.TeamId from Player p2 
			inner join Team t2 on t2.Id = p2.TeamId where PlayerId = @idp1 )
and p.PlayerId = @idp2)
and p.PlayerId not in ( @idp1,@idp2)
group by p.PlayerId
order by count(p.Loss) desc




insert into #berrince
values(@fecha, 
(select Name as Mejor from  PlayerCat
where Id = @id1),
(select number from #otra
where nombre = (select Name as Mejor from  PlayerCat
where Id = @id1)),
(select Name as Mejor from  PlayerCat
where Id = @id2),
(select number from #otra
where nombre = (select Name as Mejor from  PlayerCat
where Id = @id2)),
(select Name as Mejor from  PlayerCat
where Id = @id3),
(select number from #otra
where nombre = (select Name as Mejor from  PlayerCat
where Id = @id3)),
(select Name as Mejor from  PlayerCat
where Id = @idp1),
(select number from #otra
where nombre = (select Name as Mejor from  PlayerCat
where Id = @idp1)),
(select Name as Mejor from  PlayerCat
where Id = @idp2),
(select number from #otra
where nombre = (select Name as Mejor from  PlayerCat
where Id = @idp2)),
(select Name as Mejor from  PlayerCat
where Id = @idp3),
(select number from #otra
where nombre = (select Name as Mejor from  PlayerCat
where Id = @idp3))
)




--select * from #tmpresults
--select * from #otra
delete #otra
delete #tmpresults

FETCH NEXT FROM fechas
INTO	@fecha
	
			   		 
END  
        
CLOSE fechas
DEALLOCATE fechas


select * from #berrince
drop table #berrince
drop table #otra
drop table #tmpresults
end
GO
-- ===== campeon

CREATE PROCEDURE dbo.campeon
(
    @fecha DATETIME
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP (1)
        c.TeamId,
        tc.Name,
        ct.Campeonatos
    FROM Champions c
    INNER JOIN TeamCat tc
        ON tc.Id = c.TeamId
    INNER JOIN
    (
        SELECT
            TeamId,
            COUNT(*) AS Campeonatos
        FROM Champions
        GROUP BY TeamId
    ) ct
        ON ct.TeamId = c.TeamId
    WHERE c.ChampionshipDate = @fecha;
END

GO
-- ===== Championsdetail
create procedure dbo.Championsdetail
as begin

create table #championship
(
Fecha date,
Nombre varchar(100),
J1 varchar(20),
J2 varchar(20),
J3 varchar(20),
J4 varchar(20)
)

declare 
@fecha date,
@jugador int,
@nombre varchar (10),
@nombre2 varchar (10),
@nombre3 varchar (10),
@nombre4 varchar (10),
@members int =0,
@cuantos int = 0


declare fechas CURSOR FOR 

select ChampionshipDate from Champions 
--where ChampionshipDate = '20250821'

order by ChampionshipDate desc

OPEN	fechas  
FETCH	NEXT FROM fechas  
INTO	@fecha  

WHILE @@FETCH_STATUS = 0  
BEGIN  
			DECLARE jugadores CURSOR FOR  

			select  m.PlayerId
			from Champions c
			inner join TeamCat t on t.Id = c.TeamId
			inner join TeamMembers m on m.TeamId = t.Id
			where ChampionshipDate = @fecha

			OPEN	jugadores  
			FETCH	NEXT FROM jugadores  
			INTO	@jugador  

			set @nombre = null
			set @nombre2 = null
			set @nombre3 = null
			set @nombre4 = null
			set @members =0
			set @cuantos =0
        
			WHILE @@FETCH_STATUS = 0  
			BEGIN  
				
				print @jugador
				print @nombre
				print @nombre2
				print @nombre3
				print @nombre4

				select @members= t.Members
				from Champions c
				inner join TeamCat t on t.Id = c.TeamId
				where ChampionshipDate = @fecha


				print @members
				set @cuantos = @cuantos+1
				print @cuantos

				if @cuantos > @members
					break

				
				print @nombre
				if @nombre is null
				begin
				print 'aqui'
					select @nombre = Name from PlayerCat
					where Id = @jugador
					FETCH NEXT FROM jugadores
				INTO	@jugador

				continue

				end

				if @nombre2 is null
				begin
				print 'aqui2'
					select @nombre2 = Name from PlayerCat
					where Id = @jugador
					FETCH NEXT FROM jugadores
				INTO	@jugador
					continue
				end

				if @nombre3 is null
				begin
				print 'aqui3'
					select @nombre3 = Name from PlayerCat
					where Id = @jugador
					FETCH NEXT FROM jugadores
				INTO	@jugador
					continue
				end
	
				if @nombre4 is null
				begin
				print 'aqui4'
					select @nombre4 = Name from PlayerCat
					where Id = @jugador
				end
        
		
				FETCH NEXT FROM jugadores
				INTO	@jugador
	
			   		 
			END  
        
			CLOSE jugadores
			DEALLOCATE jugadores

			insert into #championship
			select c.ChampionshipDate, t.Name, @nombre,@nombre2,@nombre3, @nombre4
			from Champions c
			inner join TeamCat t on t.Id = c.TeamId
			where ChampionshipDate = @fecha

FETCH NEXT FROM fechas
INTO	@fecha
	
			   		 
END  
        
CLOSE fechas
DEALLOCATE fechas

select * from #championship
order by Fecha desc

drop table #championship

end
GO
-- ===== comparativa

CREATE  procedure dbo.comparativa
@fecha date-- = '20260813'
as
begin

declare
@fechapasada date

set @fechapasada = DATEADD(day,-7, @fecha)
print @fechapasada

create table #semanapasada
(
Nombre varchar(15),
Victorias int,
Derrotas int,
Goles int,
MVP int, 
Roscas int,
Asistencias int,
Salvadas int,
Autogoles int
)

create table #semana
(
Nombre varchar(15),
Victorias int,
Derrotas int,
Goles int,
MVP int, 
Roscas int,
Asistencias int,
Salvadas int,
Autogoles int
)

INSERT INTO #semana
exec resumeplayers @fecha

INSERT INTO #semanapasada
exec resumeplayers @fechapasada




select 
isnull(s.Nombre,p.Nombre) Name,
s.Victorias TWin,p.Victorias LWWin, case when s.Victorias > p.Victorias then NCHAR(9650) when s.Victorias < p.Victorias then  NCHAR(9660) else '-' end M,
s.Derrotas TLose,p.Derrotas LWLose, case when s.Derrotas > p.Derrotas then NCHAR(9650) when s.Derrotas < p.Derrotas then  NCHAR(9660) else '-' end M,
s.Goles TGoals,p.Goles LWGoals, case when s.Goles > p.Goles then NCHAR(9650) when s.Goles < p.Goles then  NCHAR(9660) else '-' end M,
s.MVP TMVP,p.MVP LWMVP, case when s.MVP > p.MVP then NCHAR(9650) when s.MVP < p.MVP then  NCHAR(9660) else '-' end M,
s.Roscas TDonuts,p.Roscas LWDonuts, case when s.Roscas > p.Roscas then NCHAR(9650) when s.Roscas < p.Roscas then  NCHAR(9660) else '-' end M,
s.Asistencias TAssist,p.Asistencias LWAssist, case when s.Asistencias > p.Asistencias then NCHAR(9650) when s.Asistencias < p.Asistencias then  NCHAR(9660) else '-' end M,
s.Salvadas TSaves,p.Salvadas LWSaves, case when s.Salvadas > p.Salvadas then NCHAR(9650) when s.Salvadas < p.Salvadas then  NCHAR(9660) else '-' end M,
s.Autogoles TOwngoal,p.Autogoles LWOwngoal, case when s.Autogoles > p.Autogoles then NCHAR(9650) when s.Autogoles < p.Autogoles then  NCHAR(9660) else '-' end M
from #semana s
full  join #semanapasada p on p.Nombre = s.Nombre

drop table #semanapasada
drop table #semana

end
GO
-- ===== comparativabyjugador
CREATE PROCEDURE dbo.comparativabyjugador
(
    @fecha DATE,
    @pId INT
)
AS
BEGIN

    SET NOCOUNT ON;

    DECLARE @fechapasada DATE;

    SELECT TOP (1)
        @fechapasada = MatchDate
    FROM Team
    WHERE MatchDate < @fecha
    GROUP BY MatchDate
    ORDER BY MatchDate DESC;

    ;WITH SemanaActual AS
    (
        SELECT
            pc.Id,
            pc.Name,
            SUM(CASE WHEN p.Win = 1 THEN 1 ELSE 0 END) AS Victorias,
            SUM(CASE WHEN p.Loss = 1 THEN 1 ELSE 0 END) AS Derrotas,
            SUM(ISNULL(p.Goals,0)) AS Goles,
            SUM(CASE WHEN p.Mvp = 1 THEN 1 ELSE 0 END) AS MVP,
            SUM(CASE WHEN p.Donuts = 1 THEN 1 ELSE 0 END) AS Roscas,
            SUM(ISNULL(p.Assists,0)) AS Asistencias,
            SUM(ISNULL(p.Saves,0)) AS Salvadas,
            SUM(ISNULL(p.Autogoals,0)) AS Autogoles
        FROM Player p
        INNER JOIN PlayerCat pc
            ON pc.Id = p.PlayerId
        WHERE p.MatchDate = @fecha
            AND pc.Id = @pId
        GROUP BY
            pc.Id,
            pc.Name
    ),
    SemanaPasada AS
    (
        SELECT
            pc.Id,
            pc.Name,
            SUM(CASE WHEN p.Win = 1 THEN 1 ELSE 0 END) AS Victorias,
            SUM(CASE WHEN p.Loss = 1 THEN 1 ELSE 0 END) AS Derrotas,
            SUM(ISNULL(p.Goals,0)) AS Goles,
            SUM(CASE WHEN p.Mvp = 1 THEN 1 ELSE 0 END) AS MVP,
            SUM(CASE WHEN p.Donuts = 1 THEN 1 ELSE 0 END) AS Roscas,
            SUM(ISNULL(p.Assists,0)) AS Asistencias,
            SUM(ISNULL(p.Saves,0)) AS Salvadas,
            SUM(ISNULL(p.Autogoals,0)) AS Autogoles
        FROM Player p
        INNER JOIN PlayerCat pc
            ON pc.Id = p.PlayerId
        WHERE p.MatchDate = @fechapasada
            AND pc.Id = @pId
        GROUP BY
            pc.Id,
            pc.Name
    ),
    Datos AS
    (
        SELECT
            ISNULL(a.Name,b.Name) AS Nombre,

            ISNULL(a.Victorias,0) AS TWin,
            ISNULL(b.Victorias,0) AS LWWin,

            ISNULL(a.Derrotas,0) AS TLose,
            ISNULL(b.Derrotas,0) AS LWLose,

            ISNULL(a.Goles,0) AS TGoals,
            ISNULL(b.Goles,0) AS LWGoals,

            ISNULL(a.MVP,0) AS TMVP,
            ISNULL(b.MVP,0) AS LWMVP,

            ISNULL(a.Roscas,0) AS TDonuts,
            ISNULL(b.Roscas,0) AS LWDonuts,

            ISNULL(a.Asistencias,0) AS TAssist,
            ISNULL(b.Asistencias,0) AS LWAssist,

            ISNULL(a.Salvadas,0) AS TSaves,
            ISNULL(b.Salvadas,0) AS LWSaves,

            ISNULL(a.Autogoles,0) AS TOwnGoal,
            ISNULL(b.Autogoles,0) AS LWOwnGoal
        FROM SemanaActual a
        FULL JOIN SemanaPasada b
            ON a.Id = b.Id
    )

    SELECT
        'Ganados' AS Estadistica,
        TWin AS Actual,
        LWWin AS Pasada,
        CASE
            WHEN TWin > LWWin THEN NCHAR(9650)
            WHEN TWin < LWWin THEN NCHAR(9660)
            ELSE '-'
        END AS Comparativa
    FROM Datos

    UNION ALL

    SELECT
        'Perdidos',
        TLose,
        LWLose,
        CASE
            WHEN TLose > LWLose THEN NCHAR(9650)
            WHEN TLose < LWLose THEN NCHAR(9660)
            ELSE '-'
        END
    FROM Datos

    UNION ALL

    SELECT
        'Goles',
        TGoals,
        LWGoals,
        CASE
            WHEN TGoals > LWGoals THEN NCHAR(9650)
            WHEN TGoals < LWGoals THEN NCHAR(9660)
            ELSE '-'
        END
    FROM Datos

    UNION ALL

    SELECT
        'MVP',
        TMVP,
        LWMVP,
        CASE
            WHEN TMVP > LWMVP THEN NCHAR(9650)
            WHEN TMVP < LWMVP THEN NCHAR(9660)
            ELSE '-'
        END
    FROM Datos

    UNION ALL

    SELECT
        'Donas',
        TDonuts,
        LWDonuts,
        CASE
            WHEN TDonuts > LWDonuts THEN NCHAR(9650)
            WHEN TDonuts < LWDonuts THEN NCHAR(9660)
            ELSE '-'
        END
    FROM Datos

    UNION ALL

    SELECT
        'Asistencias',
        TAssist,
        LWAssist,
        CASE
            WHEN TAssist > LWAssist THEN NCHAR(9650)
            WHEN TAssist < LWAssist THEN NCHAR(9660)
            ELSE '-'
        END
    FROM Datos

    UNION ALL

    SELECT
        'Salvadas',
        TSaves,
        LWSaves,
        CASE
            WHEN TSaves > LWSaves THEN NCHAR(9650)
            WHEN TSaves < LWSaves THEN NCHAR(9660)
            ELSE '-'
        END
    FROM Datos

    UNION ALL

    SELECT
        'Autogoles',
        TOwnGoal,
        LWOwnGoal,
        CASE
            WHEN TOwnGoal > LWOwnGoal THEN NCHAR(9650)
            WHEN TOwnGoal < LWOwnGoal THEN NCHAR(9660)
            ELSE '-'
        END
    FROM Datos;

END

GO
-- ===== comparativatotal

CREATE  procedure dbo.comparativatotal
@jugador varchar(15)
--declare
-- = '20260813'
as
begin

declare
@fechapasada date,
@fecha date

create table #semanapasada
(
Nombre varchar(15),
Victorias int,
Derrotas int,
Goles int,
MVP int, 
Roscas int,
Asistencias int,
Salvadas int,
Autogoles int
)

create table #semana
(
Nombre varchar(15),
Victorias int,
Derrotas int,
Goles int,
MVP int, 
Roscas int,
Asistencias int,
Salvadas int,
Autogoles int
)

create table #comparativa
(
Actual date,
Anterior date,
Name varchar(15),
TWin int,
LWWin int,
MW Nchar(2),
TLose int, 
LWLose int,
ML Nchar(2),
TGoals int,
LWGoals int,
MG Nchar(2),
TMVP int,
LWMVP int,
MM Nchar(2),
TDonuts int, 
LWDonuts int,
MD Nchar(2),
TAssist int,
LWAssist int,
MA Nchar(2),
TSaves int, 
LWSaves int,
Ms Nchar(2),
TOwngol int,
LWOwngola int,
MO Nchar(2),
)	


DECLARE fechasc CURSOR FOR  

select ChampionshipDate from Champions 
order by ChampionshipDate desc

    OPEN	fechasc  
    FETCH	NEXT FROM fechasc  
    INTO	@fecha  
        
    WHILE @@FETCH_STATUS = 0  
    BEGIN  


set @fechapasada = DATEADD(day,-7, @fecha)
--print @fechapasada


INSERT INTO #semana
exec resumeplayers @fecha

INSERT INTO #semanapasada
exec resumeplayers @fechapasada




insert into #comparativa
select 
@fecha Actual,
@fechapasada Anterior,
isnull(s.Nombre,p.Nombre) Name,
s.Victorias TWin,p.Victorias LWWin, case when s.Victorias > p.Victorias then NCHAR(9650) when s.Victorias < p.Victorias then  NCHAR(9660) else '-' end M,
s.Derrotas TLose,p.Derrotas LWLose, case when s.Derrotas > p.Derrotas then NCHAR(9650) when s.Derrotas < p.Derrotas then  NCHAR(9660) else '-' end M,
s.Goles TGoals,p.Goles LWGoals, case when s.Goles > p.Goles then NCHAR(9650) when s.Goles < p.Goles then  NCHAR(9660) else '-' end M,
s.MVP TMVP,p.MVP LWMVP, case when s.MVP > p.MVP then NCHAR(9650) when s.MVP < p.MVP then  NCHAR(9660) else '-' end M,
s.Roscas TDonuts,p.Roscas LWDonuts, case when s.Roscas > p.Roscas then NCHAR(9650) when s.Roscas < p.Roscas then  NCHAR(9660) else '-' end M,
s.Asistencias TAssist,p.Asistencias LWAssist, case when s.Asistencias > p.Asistencias then NCHAR(9650) when s.Asistencias < p.Asistencias then  NCHAR(9660) else '-' end M,
s.Salvadas TSaves,p.Salvadas LWSaves, case when s.Salvadas > p.Salvadas then NCHAR(9650) when s.Salvadas < p.Salvadas then  NCHAR(9660) else '-' end M,
s.Autogoles TOwngoal,p.Autogoles LWOwngoal, case when s.Autogoles > p.Autogoles then NCHAR(9650) when s.Autogoles < p.Autogoles then  NCHAR(9660) else '-' end M
from #semana s
full  join #semanapasada p on p.Nombre = s.Nombre and (@jugador IS NULL OR (p.Nombre in (  SELECT value FROM STRING_SPLIT(@jugador, ',')) ))
WHERE (@jugador IS NULL OR (s.Nombre in (  SELECT value FROM STRING_SPLIT(@jugador, ',')) ))

delete 	#semanapasada
delete #semana


	
	
	
	
	FETCH NEXT FROM fechasc
			INTO	@fecha
	
			   		 
    END  
        
    CLOSE fechasc
	DEALLOCATE fechasc


	select * from #comparativa

drop table #semanapasada
drop table #semana
drop table #comparativa

end
GO
-- ===== duelofecha
CREATE PROCEDURE dbo.duelofecha
(
    @team1 INT,
    @team2 INT,
    @fecha DATE
)
AS
BEGIN

    SET NOCOUNT ON;

    DECLARE
        @nombre1 VARCHAR(30),
        @nombre2 VARCHAR(30);

    SELECT @nombre1 = Name
    FROM TeamCat
    WHERE Id = @team1;

    SELECT @nombre2 = Name
    FROM TeamCat
    WHERE Id = @team2;

    ;WITH Duelos AS
    (
        SELECT
            t1.Win     AS Win1,
            t2.Win     AS Win2,

            t1.Goals   AS Goals1,
            t2.Goals   AS Goals2,

            t1.Donuts  AS Donuts1,
            t2.Donuts  AS Donuts2
        FROM Team t1
        INNER JOIN Team t2
            ON t1.MatchDate = t2.MatchDate
           AND t1.Match     = t2.Match
           AND t2.TeamId    = @team2
        WHERE t1.TeamId = @team1
          AND t1.MatchDate = @fecha
    ),
    Totales AS
    (
        SELECT
            COUNT(*) AS Partidos,

            SUM(CAST(Win1 AS INT)) AS Ganados1,
            SUM(CAST(Win2 AS INT)) AS Ganados2,

            SUM(Goals1) AS Goles1,
            SUM(Goals2) AS Goles2,

            SUM(CAST(Donuts1 AS INT)) AS Roscas1,
            SUM(CAST(Donuts2 AS INT)) AS Roscas2
        FROM Duelos
    ),
    MarcadorFrecuente AS
    (
        SELECT TOP (1)
            CONCAT(Goals1,'-',Goals2) AS Marcador,
            COUNT(*) AS Veces
        FROM Duelos
        GROUP BY Goals1, Goals2
        ORDER BY COUNT(*) DESC
    )

    SELECT

        t.Partidos,

        @nombre1 AS Equipo1,
        t.Ganados1,
        t.Goles1,
        t.Roscas1,

        CAST(
            CASE
                WHEN t.Partidos = 0 THEN 0
                ELSE t.Ganados1 * 100.0 / t.Partidos
            END
            AS DECIMAL(10,2)
        ) AS Triunfo1,

        @nombre2 AS Equipo2,
        t.Ganados2,
        t.Goles2,
        t.Roscas2,

        CAST(
            CASE
                WHEN t.Partidos = 0 THEN 0
                ELSE t.Ganados2 * 100.0 / t.Partidos
            END
            AS DECIMAL(10,2)
        ) AS Triunfo2,

        m.Marcador,
        m.Veces,

        CAST(
            CASE
                WHEN t.Partidos = 0 THEN 0
                ELSE t.Roscas1 * 100.0 / t.Partidos
            END
            AS DECIMAL(10,2)
        ) AS Probabilidadr1,

        CAST(
            CASE
                WHEN t.Partidos = 0 THEN 0
                ELSE t.Roscas2 * 100.0 / t.Partidos
            END
            AS DECIMAL(10,2)
        ) AS Probabilidadr2

    FROM Totales t
    CROSS JOIN MarcadorFrecuente m;

END

GO
-- ===== duelohistorico
CREATE PROCEDURE dbo.duelohistorico
(
    @team1 INT,
    @team2 INT
)
AS
BEGIN

    SET NOCOUNT ON;

    DECLARE
        @nombre1 VARCHAR(30),
        @nombre2 VARCHAR(30);

    SELECT @nombre1 = Name
    FROM TeamCat
    WHERE Id = @team1;

    SELECT @nombre2 = Name
    FROM TeamCat
    WHERE Id = @team2;

    ;WITH Duelos AS
    (
        SELECT
            t1.Win    AS Win1,
            t2.Win    AS Win2,

            t1.Goals  AS Goals1,
            t2.Goals  AS Goals2,

            t1.Donuts AS Donuts1,
            t2.Donuts AS Donuts2
        FROM Team t1
        INNER JOIN Team t2
            ON t1.MatchDate = t2.MatchDate
           AND t1.Match     = t2.Match
           AND t2.TeamId    = @team2
        WHERE t1.TeamId = @team1
    ),
    Totales AS
    (
        SELECT
            COUNT(*) AS Partidos,

            SUM(CAST(Win1 AS INT)) AS Ganados1,
            SUM(CAST(Win2 AS INT)) AS Ganados2,

            SUM(Goals1) AS Goles1,
            SUM(Goals2) AS Goles2,

            SUM(CAST(Donuts1 AS INT)) AS Roscas1,
            SUM(CAST(Donuts2 AS INT)) AS Roscas2
        FROM Duelos
    ),
    MarcadorFrecuente AS
    (
        SELECT TOP (1)
            CONCAT(Goals1,'-',Goals2) AS Marcador,
            COUNT(*) AS Veces
        FROM Duelos
        GROUP BY Goals1, Goals2
        ORDER BY COUNT(*) DESC,
                 Goals1 DESC,
                 Goals2 DESC
    )

    SELECT

        t.Partidos,

        @nombre1 AS Equipo1,
        ISNULL(t.Ganados1,0) AS Ganados1,
        ISNULL(t.Goles1,0) AS Goles1,
        ISNULL(t.Roscas1,0) AS Roscas1,

        CAST(
            CASE
                WHEN t.Partidos = 0 THEN 0
                ELSE t.Ganados1 * 100.0 / t.Partidos
            END
            AS DECIMAL(10,2)
        ) AS Triunfo1,

        @nombre2 AS Equipo2,
        ISNULL(t.Ganados2,0) AS Ganados2,
        ISNULL(t.Goles2,0) AS Goles2,
        ISNULL(t.Roscas2,0) AS Roscas2,

        CAST(
            CASE
                WHEN t.Partidos = 0 THEN 0
                ELSE t.Ganados2 * 100.0 / t.Partidos
            END
            AS DECIMAL(10,2)
        ) AS Triunfo2,

        ISNULL(m.Marcador,'0-0') AS Marcador,
        ISNULL(m.Veces,0) AS Veces,

        CAST(
            CASE
                WHEN t.Partidos = 0 THEN 0
                ELSE t.Roscas1 * 100.0 / t.Partidos
            END
            AS DECIMAL(10,2)
        ) AS Probabilidadr1,

        CAST(
            CASE
                WHEN t.Partidos = 0 THEN 0
                ELSE t.Roscas2 * 100.0 / t.Partidos
            END
            AS DECIMAL(10,2)
        ) AS Probabilidadr2

    FROM Totales t
    CROSS JOIN MarcadorFrecuente m;

END

GO
-- ===== duels







CREATE PROCEDURE [dbo].[duels] 
@j1  int ,
@j2 int,
@j3 int,
@j4 int,
@j5 int,
@j6 int,
@j7 int,
@j8 int ,
@fecha date 
 as begin

create table #tmpresults
(

	pj int,
	wt1 int,
	wt2 int,
	nt1 varchar(50),
	gt1 int,
	nt2 varchar(50),
	gt2 int

)



	DECLARE	
	@pj int,
	@wt1 int,
	@wt2 int,
	@nt1 varchar(50),
	@nt2 varchar(50),
	@gt1 int,
	@gt2 int,
	@teamid1 int,
	@teamid2 int,
	@query varchar(max),
	@members int =0
			
    
	
		create table #teamid(
		teamid int)

		if @j1 = 0
			set @j1 = null
		else
		begin
			set @members = @members+1
			
		end

		if @j2 = 0
			set @j2 = null
		else
		begin
			set @members = @members+1
			
		end

		if @j3 = 0
			set @j3 = null
		else
		begin
			set @members = @members+1
			
		end

		if @j4 = 0
			set @j4 = null
		else
		begin
			set @members = @members+1
			
		end

		

		set @query = ' insert into #teamid select  c.Id from TeamCat c
		inner join TeamMembers m1 on m1.TeamId = c.Id and m1.PlayerId = '+cast(@j1 as varchar) 
		+ ' inner join TeamMembers m2 on m2.TeamId = m1.TeamId and m2.PlayerId = '+cast(@j2 as varchar)

		if @members >2 
			set @query = @query+ '	inner join TeamMembers m3 on m3.TeamId = m1.TeamId and m3.PlayerId = ' +cast(@j3 as varchar) 
		if @members =4
			set @query = @query+ ' inner join TeamMembers m4 on m4.TeamId = m1.TeamId and m4.PlayerId = '+ cast(@j4 as varchar)

		set @query = @query+ ' where c.Members ='+ cast( @members as varchar)

		print @query

		  exec (@query)

		select @teamid1 = isnull(teamid,0) from #teamid

		
		
		delete #teamid

		set @members =0

		if @j5 = 0
			set @j5 = null
		else
		begin
			set @members = @members+1
			
		end

		if @j6 = 0
			set @j6 = null
		else
		begin
			set @members = @members+1
			
		end

		if @j7 = 0
			set @j7 = null
		else
		begin
			set @members = @members+1
			
		end

		if @j8 = 0
			set @j8 = null
		else
		begin
			set @members = @members+1
			
		end

		set @query = ' insert into #teamid select  c.Id from TeamCat c
		inner join TeamMembers m1 on m1.TeamId = c.Id and m1.PlayerId = '+cast(@j5 as varchar) 
		+ ' inner join TeamMembers m2 on m2.TeamId = m1.TeamId and m2.PlayerId = '+cast(@j6 as varchar)

		if @members >2 
			set @query = @query+ '	inner join TeamMembers m3 on m3.TeamId = m1.TeamId and m3.PlayerId = ' +cast(@j7 as varchar) 
		if @members =4
			set @query = @query+ ' inner join TeamMembers m4 on m4.TeamId = m1.TeamId and m4.PlayerId = '+ cast(@j8 as varchar)

		set @query = @query+ ' where c.Members ='+ cast( @members as varchar)

		print @query

		  exec (@query)

		select @teamid2 = isnull(teamid,0) from #teamid


		
		drop table #teamid







	set @nt1 = ''
	set @nt2 = ''

	set @wt1 =0
	set @wt2 =0


	select @nt1 = Name from TeamCat
	where Id = @teamid1

	select @nt2 = Name from TeamCat
	where Id = @teamid2


				select @pj = Count(*) from Team t
				inner join Team c on c.MatchDate = t.MatchDate and c.Match = t.Match and c.TeamId = @teamid2
				where t.MatchDate = @fecha
				and t.TeamId = @teamid1

				select @wt1 =Count(*) from Team t
				inner join Team c on c.MatchDate = t.MatchDate and c.Match = t.Match and c.TeamId = @teamid2
				where t.MatchDate = @fecha
				and t.TeamId = @teamid1
				and t.win = 1


				select @wt2 =Count(*) from Team t
				inner join Team c on c.MatchDate = t.MatchDate and c.Match = t.Match and c.TeamId = @teamid2
				where t.MatchDate = @fecha
				and t.TeamId = @teamid1
				and c.Win = 1



				select @gt1 =isnull(Sum(t.Goals),0) from Team t
				inner join Team c on c.MatchDate = t.MatchDate and c.Match = t.Match and c.TeamId = @teamid2
				where t.MatchDate = @fecha
				and t.TeamId = @teamid1

				select @gt2 =isnull(Sum(c.Goals),0) from Team t
				inner join Team c on c.MatchDate = t.MatchDate and c.Match = t.Match and c.TeamId = @teamid2
				where t.MatchDate = @fecha
				and t.TeamId = @teamid1





		insert into #tmpresults
		values (@pj ,@wt1 ,@wt2 ,@nt1,@gt1,@nt2,@gt2)
		
        
	


select * from #tmpresults



drop table #tmpresults
end

GO
-- ===== graficos


CREATE PROCEDURE [dbo].[graficos] 
 @fechaini datetime,
 @fechafin datetime 

 as begin

create table #tmpresults
(
	Fecha datetime,
	Marino float,
	Mayin float,
	Pp float,
	Vic float,
	Hugo float,
	Krane float,
	Rafa float,
	Ozz float
)

create table #goles
(
	Fecha datetime,
	Marino int,
	Mayin int,
	Pp int,
	Vic int,
	Hugo int,
	Krane int,
	Rafa int,
	Ozz int
)

create table #roscas
(
	Fecha datetime,
	Marino int,
	Mayin int,
	Pp int,
	Vic int,
	Hugo int,
	Krane int,
	Rafa int,
	Ozz int
)

create table #asistencias
(
	Fecha datetime,
	Marino int,
	Mayin int,
	Pp int,
	Vic int,
	Hugo int,
	Krane int,
	Rafa int,
	Ozz int
)

create table #salvadas
(
	Fecha datetime,
	Marino int,
	Mayin int,
	Pp int,
	Vic int,
	Hugo int,
	Krane int,
	Rafa int,
	Ozz int
)

	
	DECLARE	@base VARCHAR(10),
	@nombre varchar(15),
	@victorias int,
	@derrotas int,
	@goles int,
	@mvp int,
	@roscas int,
	@jugador int,
	@asistencias int,
	@salvadas int,
	@autogoles int,
	@Marino float,
	@Mayin float,
	@Pp float,
	@Vic float,
	@Hugo float,
	@Krane float,
	@Rafa float,
	@Ozz float,
	@fecha datetime,
	@calculo float,
	@Marinog int,
	@Maying int,
	@Ppg int,
	@Vicg int,
	@Hugog int,
	@Kraneg int,
	@Rafag int,
	@Ozzg int,

	@Marinor int,
	@Mayinr int,
	@Ppr int,
	@Vicr int,
	@Hugor int,
	@Kraner int,
	@Rafar int,
	@Ozzr int,

	@Marinoa int,
	@Mayina int,
	@Ppa int,
	@Vica int,
	@Hugoa int,
	@Kranea int,
	@Rafaa int,
	@Ozza int,

	@Marinos int,
	@Mayins int,
	@Pps int,
	@Vics int,
	@Hugos int,
	@Kranes int,
	@Rafas int,
	@Ozzs int

	set @fecha = @fechaini
	
	WHILE @fecha <= @fechafin
	begin

	set @Marino=0
	set @Mayin =0
	set @Pp  =0
	set @Vic  =0
	set @Hugo  =0
	set @Krane  =0
	set @Rafa  =0
	set @Ozz  =0
	set @Marinog =0
	set @Maying =0
	set @Ppg  =0
	set @Vicg  =0
	set @Hugog  =0
	set @Kraneg  =0
	set @Rafag  =0
	set @Ozzg  =0

	set @Marinor =0
	set @Mayinr =0
	set @Ppr  =0
	set @Vicr  =0
	set @Hugor  =0
	set @Kraner  =0
	set @Rafar  =0
	set @Ozzr  =0

	set @Marinoa =0
	set @Mayina =0
	set @Ppa  =0
	set @Vica  =0
	set @Hugoa  =0
	set @Kranea  =0
	set @Rafaa  =0
	set @Ozza  =0

	set @Marinos =0
	set @Mayins =0
	set @Pps  =0
	set @Vics  =0
	set @Hugos  =0
	set @Kranes  =0
	set @Rafas  =0
	set @Ozzs  =0
                                 
	DECLARE jugadores CURSOR FOR  

	select Id from PlayerCat

    OPEN	jugadores  
    FETCH	NEXT FROM jugadores  
    INTO	@jugador  
        
    WHILE @@FETCH_STATUS = 0  
    BEGIN  
			select @nombre = Name from PlayerCat
			where Id = @jugador

	set @calculo=0
		select @victorias = count(Win) from player p
		where p.MatchDate = @fecha
		and p.Win = 1
		and p.PlayerId = @jugador

		select @derrotas = count(Loss) from player p
		where p.MatchDate = @fecha
		and p.Loss = 1
		and p.PlayerId = @jugador

		begin try
		 set @calculo =  cast(@victorias as float) /(cast(@victorias as float)+cast(@derrotas as float))
		 end try
		begin catch
		set @calculo=0
		end catch

		select @goles = sum(Goals) from player p
		where p.MatchDate = @fecha
		and p.PlayerId = @jugador
		
		select @roscas = count(Donuts) from player p
		where p.MatchDate = @fecha
		and p.Donuts = 1
		and p.PlayerId = @jugador

		select @asistencias = sum(Assists) from player p
		where p.MatchDate = @fecha
		and p.PlayerId = @jugador

		select @salvadas = sum(Saves) from player p
		where p.MatchDate = @fecha
		and p.PlayerId = @jugador


		if(@nombre = 'Rafa')
		begin
			set  @Rafa = @calculo
			set  @Rafag = isnull(@goles,0)
			set  @Rafar = isnull(@roscas,0)
			set  @Rafaa = isnull(@asistencias,0)
			set  @Rafas = isnull(@salvadas,0)
		end
		if(@nombre = 'Marino')
		begin
			set  @Marino = @calculo
			set  @Marinog =  isnull(@goles,0)
			set  @Marinor =  isnull(@roscas,0)
			set  @Marinoa =  isnull(@asistencias,0)
			set  @Marinos =  isnull(@salvadas,0)
		end
		if(@nombre = 'Mayin')
		begin
			set  @Mayin = @calculo
			set  @Maying =  isnull(@goles,0)
			set  @Mayinr =  isnull(@roscas,0)
			set  @Mayina =  isnull(@asistencias,0)
			set  @Mayins =  isnull(@salvadas,0)
		end
		if(@nombre = 'Pp')
		begin
			set  @Pp = @calculo
			set  @Ppg =  isnull(@goles,0)
			set  @Ppr =  isnull(@roscas,0)
			set  @Ppa =  isnull(@asistencias,0)
			set  @Pps =  isnull(@salvadas,0)
		end
		if(@nombre = 'Krane')
		begin
			set  @Krane = @calculo
			set  @Kraneg =  isnull(@goles,0)
			set  @Kraner =  isnull(@roscas,0)
			set  @Kranea =  isnull(@asistencias,0)
			set  @Kranes =  isnull(@salvadas,0)
		end
		if(@nombre = 'Ozz')
		begin
			set  @Ozz = @calculo
			set  @Ozzg =  isnull(@goles,0)
			set  @Ozzr =  isnull(@roscas,0)
			set  @Ozza =  isnull(@asistencias,0)
			set  @Ozzs =  isnull(@salvadas,0)
		end
		if(@nombre = 'Hugo')
		begin
			set  @Hugo =@calculo
			set  @Hugog =  isnull(@goles,0)
			set  @Hugor =  isnull(@roscas,0)
			set  @Hugoa =  isnull(@asistencias,0)
			set  @Hugos =  isnull(@salvadas,0)
		end
		if(@nombre = 'Vic')
		begin
			set  @Vic = @calculo
			set  @Vicg =  isnull(@goles,0)
			set  @Vicr =  isnull(@roscas,0)
			set  @Vica =  isnull(@asistencias,0)
			set  @Vics =  isnull(@salvadas,0)
		end

		

		
		
			FETCH NEXT FROM jugadores
			INTO	@jugador
	
			   		 
    END  

       insert into #tmpresults values(@fecha,@Marino ,	@Mayin ,	@Pp ,	@Vic ,	@Hugo ,	@Krane ,	@Rafa ,	@Ozz ) 
	    insert into #goles values(@fecha,@Marinog ,	@Maying ,	@Ppg ,	@Vicg ,	@Hugog ,	@Kraneg ,	@Rafag ,	@Ozzg ) 
		 insert into #roscas values(@fecha,@Marinor ,	@Mayinr ,	@Ppr ,	@Vicr ,	@Hugor ,	@Kraner ,	@Rafar ,	@Ozzr ) 
		 insert into #asistencias values(@fecha,@Marinoa ,	@Mayina ,	@Ppa ,	@Vica ,	@Hugoa ,	@Kranea ,	@Rafaa ,	@Ozza ) 
		 insert into #salvadas values(@fecha,@Marinos ,	@Mayins ,	@Pps ,	@Vics ,	@Hugos ,	@Kranes ,	@Rafas ,	@Ozzs ) 
    CLOSE jugadores
	DEALLOCATE jugadores

	set @fecha =  DATEADD(day, 7, @fecha)
	end




select * from #tmpresults
order by Fecha asc

select * from #goles
order by Fecha asc

select * from #roscas
order by Fecha asc

select * from #asistencias
order by Fecha asc

select * from #salvadas
order by Fecha asc

drop table #tmpresults
drop table #goles
drop table #roscas
drop table #asistencias
drop table #salvadas
end

GO
-- ===== insertplayer




CREATE PROCEDURE [dbo].[insertplayer]
@playerId INT,
@teamId int,
@win bit,
@loss bit,
@mvp bit,
@donut bit,
@goals INT,
@matchDate Date,
@assists int,
@saves int,
@autogoals int
AS
BEGIN	


INSERT INTO  Player (PlayerId, TeamId,Win,Loss,Mvp,Donuts,Goals,MatchDate,Assists, Saves,Autogoals)
VALUES(@playerId, @teamId, @win,@loss,@mvp,@donut,@goals,@matchDate,@assists,@saves,@autogoals);

 

END



GO
-- ===== insertteam

CREATE PROCEDURE [dbo].[insertteam]
@win bit ,
@loss bit ,
@donut bit,
@goals INT ,
@matchDate Date ,
@match int ,
@campeon bit , 
@j1 int,
@j2 int ,
@j3 int,
@j4 int 
as 
begin

declare
@name varchar(50),
@name1 varchar(50),
@name2 varchar(50),
@name3 varchar(50),
@name4 varchar(50),
@members int = 0,
@query varchar(max),
@id int = 0

create table #teamid(
teamid int)

if @j1 = 0
	set @j1 = null
else
begin
	set @members = @members+1
	 select @name1 = Name from PlayerCat where Id =  @j1
end

if @j2 = 0
	set @j2 = null
else
begin
	set @members = @members+1
	 select  @name2 = Name from PlayerCat where Id =  @j2
end

if @j3 = 0
	set @j3 = null
else
begin
	set @members = @members+1
	select  @name3 = Name from PlayerCat where Id =  @j3
end

if @j4 = 0
	set @j4 = null
else
begin
	set @members = @members+1
	select  @name4 = Name from PlayerCat where Id =  @j4
end

set @name = @name1 +' '+ @name2 +' '+ isnull(@name3,'') + ' '+ isnull(@name4,'')

set @query = ' insert into #teamid select  c.Id from TeamCat c
inner join TeamMembers m1 on m1.TeamId = c.Id and m1.PlayerId = '+cast(@j1 as varchar) 
+ ' inner join TeamMembers m2 on m2.TeamId = m1.TeamId and m2.PlayerId = '+cast(@j2 as varchar)

if @members >2 
	set @query = @query+ '	inner join TeamMembers m3 on m3.TeamId = m1.TeamId and m3.PlayerId = ' +cast(@j3 as varchar) 
if @members =4
	set @query = @query+ ' inner join TeamMembers m4 on m4.TeamId = m1.TeamId and m4.PlayerId = '+ cast(@j4 as varchar)

set @query = @query+ ' where c.Members ='+ cast( @members as varchar)

print @query

  exec (@query)

select @id = isnull(teamid,0) from #teamid

drop table #teamid



if @id = 0
begin
	 insert into TeamCat(Name,Members,Activo)
	 values (@name,@members,1)
	 set @id =  SCOPE_IDENTITY()
	 print @id
	 

	 select * from TeamCat where Id = @id

	 insert into TeamMembers(TeamId,PlayerId)
	 values (@id,@j1)

	 insert into TeamMembers(TeamId,PlayerId)
	 values (@id,@j2)

	 if @j3 is not null
	 insert into TeamMembers(TeamId,PlayerId) values (@id,@j3)

	 if @j4 is not null 
	 insert into TeamMembers(TeamId,PlayerId)  values (@id,@j4)

	 select * from TeamMembers where TeamId = @id

end

INSERT INTO  Team (TeamId,Win,Loss,Donuts,Goals,MatchDate,Match)
OUTPUT Inserted.Id
VALUES(@id,@win,@loss,@donut,@goals,@matchDate,@match);


if @campeon =1
	begin 

	insert into Champions (TeamId, ChampionshipDate)
	values(@id ,@matchDate)
end

end











GO
-- ===== numbers
CREATE PROCEDURE dbo.numbers
(
    @fecha DATETIME
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        COUNT(DISTINCT Match) AS Partidos,
        COUNT(DISTINCT TeamId) AS Equipos,
        SUM(CASE WHEN Donuts = 1 THEN 1 ELSE 0 END) AS Roscas
    FROM Team
    WHERE MatchDate = @fecha;
END

GO
-- ===== resumeplayers
CREATE PROCEDURE dbo.resumeplayers
(
    @fecha DATETIME
)
AS
BEGIN

    SELECT
        pc.Name AS nombre,
        SUM(CASE WHEN p.Win = 1 THEN 1 ELSE 0 END) AS victorias,
        SUM(CASE WHEN p.Loss = 1 THEN 1 ELSE 0 END) AS derrotas,
        ISNULL(SUM(p.Goals),0) AS goles,
        SUM(CASE WHEN p.Mvp = 1 THEN 1 ELSE 0 END) AS mvp,
        SUM(CASE WHEN p.Donuts = 1 THEN 1 ELSE 0 END) AS roscas,
        ISNULL(SUM(p.Assists),0) AS asistencias,
        ISNULL(SUM(p.Saves),0) AS salvadas,
        ISNULL(SUM(p.Autogoals),0) AS autogoles
    FROM PlayerCat pc
    INNER JOIN Player p
        ON p.PlayerId = pc.Id
    WHERE p.MatchDate = @fecha
    GROUP BY
        pc.Name
    HAVING
        SUM(CASE WHEN p.Win = 1 THEN 1 ELSE 0 END) > 0
        OR
        SUM(CASE WHEN p.Loss = 1 THEN 1 ELSE 0 END) > 0
    ORDER BY
        victorias DESC,
        mvp DESC;

END
GO
-- ===== resumeplayerstotals
CREATE PROCEDURE [dbo].[resumeplayerstotals] 


 as begin

create table #tmpresults
(
	nombre varchar(15),
	Pj int,
	victorias int,
	derrotas int,
	goles int,
	mvp int,
	roscas int,
	wr float(2),
	pmdroscas float(3),
	pmdmvp float(3),
	pmdgoles float(3),
	campeonatos int,
	rachaganadora int,
	rachaperdedora int



)



	DECLARE	@base VARCHAR(10),
	@nombre varchar(15),
	@pj int,
	@victorias int,
	@derrotas int,
	@goles int,
	@mvp int,
	@roscas int,
	@jugador int,
	@pmdgoles float(1),
	@pmdmvp float(1),
	@pmdroscas float(1),
	@wr float(2),
	@suma int,
	@campeonatos int =0,
	@racha int =0,
	@rachap int =0
			
                                 
	DECLARE jugadores CURSOR FOR  

	select Id from PlayerCat


    OPEN	jugadores  
    FETCH	NEXT FROM jugadores  
    INTO	@jugador  
        
    WHILE @@FETCH_STATUS = 0  
    BEGIN  
			select @nombre = Name from PlayerCat
			where Id = @jugador

	
		select @victorias = count(Win) from player p
		where  p.Win = 1
		and p.PlayerId = @jugador

		select @derrotas = count(Loss) from player p
		where  p.Loss = 1
		and p.PlayerId = @jugador

		select @roscas = count(Donuts) from player p
		where  p.Donuts = 1
		and p.PlayerId = @jugador

		select @mvp = count(Mvp) from player p
		where p.Mvp = 1
		and p.PlayerId = @jugador

		select @goles = sum(Goals) from player p
		where  p.PlayerId = @jugador


		set @pj = @victorias + @derrotas

		if @pj > 0
		begin
		set @wr=@victorias*100/@pj
		set @pmdroscas = @roscas/CONVERT(float(1),@pj)
		set @pmdmvp = @mvp/CONVERT(float(1),@pj)
		set @pmdgoles = @goles/CONVERT(float(1),@pj)
		end
		else 
		begin 
		set @wr=0
		set @pmdroscas =0
		set @pmdmvp = 0
		set @pmdgoles = 0
		end


		set @campeonatos = 0

		select @campeonatos = count(*) from Champions c
		inner join TeamCat t on t.Id = c.TeamId
		inner join TeamMembers m on m.TeamId = t.Id and m.PlayerId =  @jugador

	

		exec @racha = streakbyplayer @jugador
		exec @rachap = streakLoosebyplayer @jugador
		

		insert into #tmpresults
		values (@nombre ,@pj,	@victorias ,@derrotas ,	@goles ,	@mvp ,	@roscas,@wr,@pmdroscas,@pmdmvp,@pmdgoles, @campeonatos,@racha,@rachap )
		
        
		
			FETCH NEXT FROM jugadores
			INTO	@jugador
	
			   		 
    END  
        
    CLOSE jugadores
	DEALLOCATE jugadores


select * from #tmpresults
where victorias >0 or derrotas > 0 or campeonatos >0
order by victorias desc, mvp desc

drop table #tmpresults

end

GO
-- ===== resumeplayerstotalsbyyear
CREATE PROCEDURE dbo.resumeplayerstotalsbyyear
(
    @anio INT
)
AS
BEGIN

    SET NOCOUNT ON;

    DECLARE
        @FechaInicio DATE = DATEFROMPARTS(@anio,1,1),
        @FechaFin DATE = DATEFROMPARTS(@anio + 1,1,1);

    CREATE TABLE #tmpresults
    (
        Nombre VARCHAR(15),
        PJ INT,
        Victorias INT,
        Derrotas INT,
        Goles INT,
        Asistencias INT,
        Salvadas INT,
        Autogoles INT,
        MVP INT,
        Roscas INT,
        WR FLOAT,
        PMDRoscas FLOAT,
        PMDMVP FLOAT,
        PMDGoles FLOAT,
        Campeonatos INT,
        RachaGanadora INT,
        RachaPerdedora INT
    );

    DECLARE
        @Jugador INT,
        @Racha INT,
        @RachaP INT;

    ;WITH PlayerStats AS
    (
        SELECT
            p.PlayerId,

            SUM(CASE WHEN p.Win = 1 THEN 1 ELSE 0 END) AS Victorias,
            SUM(CASE WHEN p.Loss = 1 THEN 1 ELSE 0 END) AS Derrotas,
            SUM(CASE WHEN p.Donuts = 1 THEN 1 ELSE 0 END) AS Roscas,
            SUM(CASE WHEN p.Mvp = 1 THEN 1 ELSE 0 END) AS MVP,

            ISNULL(SUM(p.Goals),0) AS Goles,
            ISNULL(SUM(p.Assists),0) AS Asistencias,
            ISNULL(SUM(p.Saves),0) AS Salvadas,
            ISNULL(SUM(p.Autogoals),0) AS Autogoles

        FROM Player p
        WHERE p.MatchDate >= @FechaInicio
        AND p.MatchDate < @FechaFin
        GROUP BY p.PlayerId
    ),
    Championships AS
    (
        SELECT
            tm.PlayerId,
            COUNT(*) AS Campeonatos
        FROM Champions c
        INNER JOIN TeamMembers tm
            ON tm.TeamId = c.TeamId
        WHERE c.ChampionshipDate >= @FechaInicio
        AND c.ChampionshipDate < @FechaFin
        GROUP BY tm.PlayerId
    )
    SELECT
        pc.Id,
        pc.Name,

        ISNULL(ps.Victorias,0) +
        ISNULL(ps.Derrotas,0) AS PJ,

        ISNULL(ps.Victorias,0) AS Victorias,
        ISNULL(ps.Derrotas,0) AS Derrotas,

        ISNULL(ps.Goles,0) AS Goles,
        ISNULL(ps.Asistencias,0) AS Asistencias,
        ISNULL(ps.Salvadas,0) AS Salvadas,
        ISNULL(ps.Autogoles,0) AS Autogoles,

        ISNULL(ps.MVP,0) AS MVP,
        ISNULL(ps.Roscas,0) AS Roscas,

        ISNULL(ch.Campeonatos,0) AS Campeonatos

    INTO #Resumen
    FROM PlayerCat pc
    LEFT JOIN PlayerStats ps
        ON ps.PlayerId = pc.Id
    LEFT JOIN Championships ch
        ON ch.PlayerId = pc.Id;

    DECLARE Jugadores CURSOR FAST_FORWARD FOR
    SELECT Id
    FROM #Resumen;

    OPEN Jugadores;

    FETCH NEXT FROM Jugadores
    INTO @Jugador;

    WHILE @@FETCH_STATUS = 0
    BEGIN

        SET @Racha = 0;
        SET @RachaP = 0;

        EXEC @Racha = dbo.streakbyplayer @Jugador;
        EXEC @RachaP = dbo.streakLoosebyplayer @Jugador;

        INSERT INTO #tmpresults
        SELECT
            Name,

            PJ,
            Victorias,
            Derrotas,

            Goles,
            Asistencias,
            Salvadas,
            Autogoles,

            MVP,
            Roscas,

            CASE
                WHEN PJ > 0
                THEN CAST(Victorias * 100.0 / PJ AS DECIMAL(10,2))
                ELSE 0
            END,

            CASE
                WHEN PJ > 0
                THEN CAST(Roscas * 1.0 / PJ AS DECIMAL(10,3))
                ELSE 0
            END,

            CASE
                WHEN PJ > 0
                THEN CAST(MVP * 1.0 / PJ AS DECIMAL(10,3))
                ELSE 0
            END,

            CASE
                WHEN PJ > 0
                THEN CAST(Goles * 1.0 / PJ AS DECIMAL(10,3))
                ELSE 0
            END,

            Campeonatos,
            @Racha,
            @RachaP

        FROM #Resumen
        WHERE Id = @Jugador;

        FETCH NEXT FROM Jugadores
        INTO @Jugador;

    END

    CLOSE Jugadores;
    DEALLOCATE Jugadores;

    SELECT *
    FROM #tmpresults
    WHERE Victorias > 0
       OR Derrotas > 0
       OR Campeonatos > 0
    ORDER BY Victorias DESC,
             MVP DESC;

    DROP TABLE #Resumen;
    DROP TABLE #tmpresults;

END

GO
-- ===== resumeteams
CREATE PROCEDURE dbo.resumeteams
(
    @fecha DATE
)
AS
BEGIN

    SET NOCOUNT ON;

    SELECT
        tc.Name AS Nombre,
        t.TeamId AS Id,
        COUNT(*) AS PJ,
        SUM(CASE WHEN t.Win = 1 THEN 1 ELSE 0 END) AS Victorias,
        SUM(CASE WHEN t.Loss = 1 THEN 1 ELSE 0 END) AS Derrotas,
        ISNULL(SUM(t.Goals),0) AS Goles,
        SUM(CASE WHEN t.Donuts = 1 THEN 1 ELSE 0 END) AS Roscas,
        CAST(
            100.0 *
            SUM(CASE WHEN t.Win = 1 THEN 1 ELSE 0 END)
            / NULLIF(COUNT(*),0)
            AS DECIMAL(10,2)
        ) AS Wr
    FROM Team t
        INNER JOIN TeamCat tc
            ON tc.Id = t.TeamId
    WHERE t.MatchDate = @fecha
    GROUP BY
        t.TeamId,
        tc.Name
    ORDER BY
        Wr DESC,
        PJ DESC,
        Roscas ASC;

END

GO
-- ===== resumeteamstotals

CREATE PROCEDURE [dbo].[resumeteamstotals] 

 as begin

create table #tmpresults
(
	Nombre varchar(100),
	Id int,
	PJ int,
	victorias int,
	derrotas int,
	goles int,
	roscas int,
	Wr float, 
	campeonatos int,
	Miembros int

)



	DECLARE	
	@name varchar(100),
	@pj int,
	@victorias int,
	@derrotas int,
	@goles int,
	@roscas int,
	@wr float,
	@equipo int,
	@campeonatos int,
	@miembros int
			
                                 
	DECLARE equipos CURSOR FOR  

	select  t.TeamId  from team t
		--and t.TeamId = 1235
		group by t.TeamId


    OPEN	equipos  
    FETCH	NEXT FROM equipos  
    INTO	@equipo  
        
    WHILE @@FETCH_STATUS = 0  
    BEGIN  

	set @name = ''
	set @pj =0
	set @victorias =0
	set @derrotas =0
	set @goles =0
	set @roscas =0
	set @wr =0


			select @name = Name from TeamCat
			where Id = @equipo

			select @miembros = Members from TeamCat
			where Id = @equipo

			select @campeonatos = count(*) from Champions 
			where TeamId = @equipo


			select  @pj = count(*)  from team t
			where t.TeamId = @equipo
			group by t.TeamId

			select  @victorias = count(Win)  from team t
			where  t.TeamId = @equipo
			and t.Win = 1
			group by t.TeamId

			select  @derrotas = count(Loss)  from team t
			where  t.TeamId = @equipo
			and t.Loss = 1
			group by t.TeamId

			select  @roscas = count(Donuts)  from team t
			where  t.TeamId = @equipo
			and t.Donuts = 1
			group by t.TeamId
	
	select   @goles = sum(Goals)  from team t
			where  t.TeamId = @equipo
			group by t.TeamId

		set @wr = (@victorias*100)/@pj


		insert into #tmpresults
		values (@name ,@equipo,@pj,	@victorias ,@derrotas ,	@goles  ,	@roscas,@wr,@campeonatos,@miembros)
		
        
		
			FETCH NEXT FROM equipos
			INTO	@equipo
	
			   		 
    END  
        
    CLOSE equipos
	DEALLOCATE equipos


select * from #tmpresults
order by Wr desc, Pj desc, roscas asc


drop table #tmpresults

end

GO
-- ===== resumeteamstotalsbyteam
CREATE PROCEDURE dbo.resumeteamstotalsbyteam
(
    @j1 INT,
    @j2 INT,
    @j3 INT,
    @j4 INT,
    @fecha DATE
)
AS
BEGIN

    SET NOCOUNT ON;

    DECLARE @members INT = 0;
    DECLARE @teamid INT;

    IF @j1 = 0 SET @j1 = NULL ELSE SET @members += 1;
    IF @j2 = 0 SET @j2 = NULL ELSE SET @members += 1;
    IF @j3 = 0 SET @j3 = NULL ELSE SET @members += 1;
    IF @j4 = 0 SET @j4 = NULL ELSE SET @members += 1;

    ;WITH EquiposValidos AS
    (
        SELECT tm.TeamId
        FROM TeamMembers tm
        WHERE tm.PlayerId IN (@j1,@j2,@j3,@j4)
        GROUP BY tm.TeamId
        HAVING COUNT(DISTINCT tm.PlayerId) = @members
    )
    SELECT TOP (1)
        @teamid = tc.Id
    FROM TeamCat tc
    INNER JOIN EquiposValidos ev
        ON ev.TeamId = tc.Id
    WHERE tc.Members = @members;

    SELECT
        tc.Id,
        tc.Name AS Nombre,

        ISNULL(h.Victorias,0) AS Victorias,
        ISNULL(h.Derrotas,0) AS Derrotas,

        ISNULL(c.Campeonatos,0) AS Campeonatos,

        ISNULL(d.PJ,0) AS PJ,
        ISNULL(d.TW,0) AS TW,
        ISNULL(d.TL,0) AS TL,
        ISNULL(d.TD,0) AS TD,
        ISNULL(d.TG,0) AS TG

    FROM TeamCat tc

    OUTER APPLY
    (
        SELECT
            SUM(CASE WHEN Win = 1 THEN 1 ELSE 0 END) AS Victorias,
            SUM(CASE WHEN Loss = 1 THEN 1 ELSE 0 END) AS Derrotas
        FROM Team t
        WHERE t.TeamId = tc.Id
    ) h

    OUTER APPLY
    (
        SELECT
            COUNT(*) AS Campeonatos
        FROM Champions c
        WHERE c.TeamId = tc.Id
    ) c

    OUTER APPLY
    (
        SELECT
            COUNT(*) AS PJ,
            SUM(CASE WHEN Win = 1 THEN 1 ELSE 0 END) AS TW,
            SUM(CASE WHEN Loss = 1 THEN 1 ELSE 0 END) AS TL,
            SUM(CASE WHEN Donuts = 1 THEN 1 ELSE 0 END) AS TD,
            ISNULL(SUM(Goals),0) AS TG
        FROM Team t
        WHERE t.TeamId = tc.Id
          AND t.MatchDate = @fecha
    ) d

    WHERE tc.Id = @teamid;

END

GO
-- ===== resumeteamstotalsbyyear



CREATE PROCEDURE [dbo].[resumeteamstotalsbyyear] 
@anio int
 as begin

create table #tmpresults
(
	Nombre varchar(100),
	Id int,
	PJ int,
	victorias int,
	derrotas int,
	goles int,
	roscas int,
	Wr float, 
	campeonatos int,
	Miembros int

)



	DECLARE	
	@name varchar(100),
	@pj int,
	@victorias int,
	@derrotas int,
	@goles int,
	@roscas int,
	@wr float,
	@equipo int,
	@campeonatos int,
	@miembros int
			
                                 
	DECLARE equipos CURSOR FOR  

	select  t.TeamId  from team t
	inner join TeamCat c on c.Id = t.TeamId and c.Activo = 1
	where   DATEPART(year, t.MatchDate) = @anio
		--and t.TeamId = 1235
		group by t.TeamId


    OPEN	equipos  
    FETCH	NEXT FROM equipos  
    INTO	@equipo  
        
    WHILE @@FETCH_STATUS = 0  
    BEGIN  

	set @name = ''
	set @pj =0
	set @victorias =0
	set @derrotas =0
	set @goles =0
	set @roscas =0
	set @wr =0


			select @name = Name from TeamCat
			where Id = @equipo

			select @miembros = Members from TeamCat
			where Id = @equipo

			select @campeonatos = count(*) from Champions 
			where TeamId = @equipo


			select  @pj = count(*)  from team t
			where t.TeamId = @equipo
			and DATEPART(year, t.MatchDate) = @anio
			group by t.TeamId

			select  @victorias = count(Win)  from team t
			where  t.TeamId = @equipo
			and t.Win = 1
			and DATEPART(year, t.MatchDate) = @anio
			group by t.TeamId

			select  @derrotas = count(Loss)  from team t
			where  t.TeamId = @equipo
			and t.Loss = 1
			and DATEPART(year, t.MatchDate) = @anio
			group by t.TeamId

			select  @roscas = count(Donuts)  from team t
			where  t.TeamId = @equipo
			and t.Donuts = 1
			and DATEPART(year, t.MatchDate) = @anio
			group by t.TeamId
	
	select   @goles = sum(Goals)  from team t
			where  t.TeamId = @equipo
			and DATEPART(year, t.MatchDate) = @anio
			group by t.TeamId

		set @wr = (@victorias*100)/@pj


		insert into #tmpresults
		values (@name ,@equipo,@pj,	@victorias ,@derrotas ,	@goles  ,	@roscas,@wr,@campeonatos,@miembros)
		
        
		
			FETCH NEXT FROM equipos
			INTO	@equipo
	
			   		 
    END  
        
    CLOSE equipos
	DEALLOCATE equipos


select * from #tmpresults
order by Wr desc, Pj desc, roscas asc


drop table #tmpresults

end

GO
-- ===== streak
create procedure [dbo].[streak]
as
begin

	create table #streak
	(
		Name varchar(15),
		Streak int
	)

	declare @fecha date,
	@playerId int,
	@cuantos int,
	@nombre varchar(15), 
	@total int
	
DECLARE jugador_cursor CURSOR FOR  

SELECT  
		Id  
FROM PlayerCat  
order by Id 


OPEN	jugador_cursor  
FETCH	NEXT FROM jugador_cursor  
INTO	@playerId  
        
WHILE @@FETCH_STATUS = 0  
BEGIN  
					
					set @total =0

					select @nombre = Name from PlayerCat
					where Id = @playerId



					DECLARE fecha_cursor CURSOR FOR  

					SELECT  
							cast(ChampionshipDate as date)  
					FROM	Champions  
					--where ChampionshipDate <'2025/07/30'
					order by ChampionshipDate desc


					OPEN	fecha_cursor  
					FETCH	NEXT FROM fecha_cursor  
					INTO	@fecha  
        
					WHILE @@FETCH_STATUS = 0  
					BEGIN  

						

						select @cuantos = count(*) from Champions c
						inner join TeamCat t on t.Id = c.TeamId 
						inner join TeamMembers m on m.TeamId = t.Id and m.PlayerId = @playerId 
						where ChampionshipDate = @fecha
						
						if @cuantos >0
							set @total = @total+1
						else
							break

					FETCH NEXT FROM fecha_cursor
					INTO	@fecha

			   		 
					END  
        
					CLOSE fecha_cursor
					DEALLOCATE fecha_cursor


					insert into #streak
					values (@nombre, @total)


	FETCH NEXT FROM jugador_cursor
INTO	@playerId

			   		 
END  
        
CLOSE jugador_cursor
DEALLOCATE jugador_cursor

select * from #streak
where Streak >0

drop table #streak

end

GO
-- ===== streakbyplayer
CREATE procedure [dbo].[streakbyplayer]
@playerId int
as
begin


	declare @fecha date,
	@cuantos int,
	@nombre varchar(15), 
	@total int
	

	set @total =0

	select @nombre = Name from PlayerCat
	where Id = @playerId



	DECLARE fecha_cursor CURSOR FOR  

	SELECT  
			cast(ChampionshipDate as date)  
	FROM	Champions  
	--where ChampionshipDate <'2025/07/30'
	order by ChampionshipDate desc


	OPEN	fecha_cursor  
	FETCH	NEXT FROM fecha_cursor  
	INTO	@fecha  
        
	WHILE @@FETCH_STATUS = 0  
	BEGIN  

						

			select @cuantos = count(*) from Champions c
			inner join TeamCat t on t.Id = c.TeamId 
			inner join TeamMembers m on m.TeamId = t.Id and m.PlayerId = @playerId
			where ChampionshipDate = @fecha
						
			if @cuantos >0
				set @total = @total+1
			else
				break

		FETCH NEXT FROM fecha_cursor
		INTO	@fecha

			   		 
		END  
        
			CLOSE fecha_cursor
			DEALLOCATE fecha_cursor


	return 		@total	

			   		 


end

GO
-- ===== streakLoose
create procedure [dbo].[streakLoose]
as
begin

	create table #streak
	(
		Name varchar(15),
		Streak int
	)

	declare @fecha date,
	@playerId int,
	@cuantos int,
	@nombre varchar(15), 
	@total int
	
DECLARE jugador_cursor CURSOR FOR  

SELECT  
		Id  
FROM PlayerCat 
where Id between 1 and 7
order by Id 


OPEN	jugador_cursor  
FETCH	NEXT FROM jugador_cursor  
INTO	@playerId  
        
WHILE @@FETCH_STATUS = 0  
BEGIN  
					
					set @total =0

					select @nombre = Name from PlayerCat
					where Id = @playerId
					



					DECLARE fecha_cursor CURSOR FOR  

					SELECT  
							cast(ChampionshipDate as date)  
					FROM	Champions  
					--where ChampionshipDate <'2025/07/30'
					order by ChampionshipDate desc


					OPEN	fecha_cursor  
					FETCH	NEXT FROM fecha_cursor  
					INTO	@fecha  
        
					WHILE @@FETCH_STATUS = 0  
					BEGIN  

						

						select @cuantos = count(*) from Champions c
						inner join TeamCat t on t.Id = c.TeamId 
						inner join TeamMembers m on m.TeamId = t.Id and m.PlayerId = @playerId
						where ChampionshipDate = @fecha
						
						if @cuantos =0
							set @total = @total+1
						else
							break

					FETCH NEXT FROM fecha_cursor
					INTO	@fecha

			   		 
					END  
        
					CLOSE fecha_cursor
					DEALLOCATE fecha_cursor


					insert into #streak
					values (@nombre, @total)


	FETCH NEXT FROM jugador_cursor
INTO	@playerId

			   		 
END  
        
CLOSE jugador_cursor
DEALLOCATE jugador_cursor

select * from #streak
where Streak >0

drop table #streak

end

GO
-- ===== streakLoosebyplayer
CREATE procedure [dbo].[streakLoosebyplayer]
@playerId int
as
begin



	declare @fecha date,
	@cuantos int,
	@nombre varchar(15), 
	@total int
	
			
set @total =0

		

if @playerId >0 and @playerId < 8

begin

DECLARE fecha_cursor CURSOR FOR  

SELECT  
		cast(ChampionshipDate as date)  
FROM	Champions  
--where ChampionshipDate <'2025/07/30'
order by ChampionshipDate desc


OPEN	fecha_cursor  
FETCH	NEXT FROM fecha_cursor  
INTO	@fecha  
        
WHILE @@FETCH_STATUS = 0  
BEGIN  

						

	select @cuantos = count(*) from Champions c
	inner join TeamCat t on t.Id = c.TeamId 
	inner join TeamMembers m on m.TeamId = t.Id and m.PlayerId =  @playerId

	where ChampionshipDate = @fecha
						
	if @cuantos = 0
		set @total = @total+1
	else
		break

FETCH NEXT FROM fecha_cursor
INTO	@fecha

			   		 
END  
        
CLOSE fecha_cursor
DEALLOCATE fecha_cursor
end

return @total





end

GO
-- ===== worts



CREATE procedure [dbo].[worts]
 
@fecha datetime 
as begin


declare @id1 int,
 @id2 int,
  @id3 int

/*select  top 1 @id1 = PlayerId from Player
where MatchDate = @fecha
and Loss = 1
group by PlayerId
order by count(Loss) desc*/

select top 1 @id1 = PlayerId from Player
where MatchDate = @fecha
and Donuts = 1
and PlayerId in (select PlayerId from Player
where MatchDate = @fecha
and Loss = 1 
group by PlayerId
having count(Loss) = (
select top 1 count(Loss) from Player
where MatchDate = @fecha
and Loss = 1 
group by PlayerId
order by  count(Loss) desc))
group by PlayerId
order by count(Loss) desc


select top 1 @id2 =PlayerId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate = @fecha
and p.Loss = 1
and t.TeamId in (select distinct t2.TeamId from Player p2 
			inner join Team t2 on t2.Id = p2.TeamId where PlayerId = @id1 )
and p.PlayerId != @id1
group by p.PlayerId
order by count(p.Loss) desc


select top 1 @id3 =PlayerId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate = @fecha
and p.Donuts = 1
and p.Loss = 1
and t.TeamId in (select t.TeamId from Player p
inner join Team t on t.Id = p.TeamId
where p.MatchDate =@fecha
and p.Loss = 1
and t.TeamId in (select distinct t2.TeamId from Player p2 
			inner join Team t2 on t2.Id = p2.TeamId where PlayerId = @id1 )
and p.PlayerId = @id2)
and p.PlayerId not in ( @id1,@id2)
group by p.PlayerId
order by count(p.Loss) desc


select Name as Peor from  PlayerCat
where Id = @id1

select Name as Dupla from PlayerCat
where Id in (@id1,@id2)

select Name as Tercia from PlayerCat
where Id in (@id1,@id2, @id3)



end

GO
-- ===== worts2
CREATE PROCEDURE dbo.worts2
(
    @fecha DATE
)
AS
BEGIN

    SET NOCOUNT ON;

    DECLARE
        @id1 INT,
        @id2 INT,
        @id3 INT,
        @teamId INT;

    ;WITH LossByPlayer AS
    (
        SELECT
            PlayerId,
            COUNT(*) AS Losses
        FROM Player
        WHERE MatchDate = @fecha
          AND Loss = 1
        GROUP BY PlayerId
    ),
    TopLosses AS
    (
        SELECT MAX(Losses) AS MaxLosses
        FROM LossByPlayer
    )
    SELECT TOP (1)
        @id1 = p.PlayerId
    FROM Player p
    INNER JOIN LossByPlayer l
        ON l.PlayerId = p.PlayerId
    CROSS JOIN TopLosses tl
    WHERE p.MatchDate = @fecha
      AND p.Donuts = 1
      AND l.Losses = tl.MaxLosses
    GROUP BY p.PlayerId
    ORDER BY COUNT(*) DESC;

    SELECT TOP (1)
        @teamId = t.TeamId
    FROM Player p
    INNER JOIN Team t
        ON t.Id = p.TeamId
    WHERE p.PlayerId = @id1
      AND p.MatchDate = @fecha;

    ;WITH TeamLosers AS
    (
        SELECT
            p.PlayerId,
            SUM(CASE WHEN p.Loss = 1 THEN 1 ELSE 0 END) AS Losses
        FROM Player p
        INNER JOIN Team t
            ON t.Id = p.TeamId
        WHERE p.MatchDate = @fecha
          AND t.TeamId = @teamId
          AND p.PlayerId <> @id1
        GROUP BY p.PlayerId
    )
    SELECT TOP (1)
        @id2 = PlayerId
    FROM TeamLosers
    ORDER BY Losses DESC, PlayerId;

    ;WITH TeamLosers AS
    (
        SELECT
            p.PlayerId,
            SUM(CASE WHEN p.Loss = 1 THEN 1 ELSE 0 END) AS Losses,
            SUM(CASE WHEN p.Donuts = 1 THEN 1 ELSE 0 END) AS Donuts
        FROM Player p
        INNER JOIN Team t
            ON t.Id = p.TeamId
        WHERE p.MatchDate = @fecha
          AND t.TeamId = @teamId
          AND p.PlayerId NOT IN (@id1,@id2)
        GROUP BY p.PlayerId
    )
    SELECT TOP (1)
        @id3 = PlayerId
    FROM TeamLosers
    WHERE Donuts > 0
    ORDER BY Losses DESC, Donuts DESC, PlayerId;

    SELECT Name AS Peor
    FROM PlayerCat
    WHERE Id = @id1;

    SELECT Name AS Dupla
    FROM PlayerCat
    WHERE Id = @id2;

    SELECT Name AS Tercia
    FROM PlayerCat
    WHERE Id = @id3;

END

GO
