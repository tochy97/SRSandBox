UPDATE public."User"
	SET "Diamond"=999999999


update public."Building" set "Level" = 70 where "UserId" = '8a7e0b65-f021-4062-9b07-7ec0f5f0d54f';
UPDATE public."User" set "Level"=70, "WallLevel"=70 where "Id" = '8a7e0b65-f021-4062-9b07-7ec0f5f0d54f';

select * from public."User"