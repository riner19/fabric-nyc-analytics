DROP TABLE IF EXISTS dbo.DimDate;
CREATE TABLE dbo.DimDate AS
SELECT date_key, year, quarter, month, day,
       day_of_week, day_name,
       CAST(is_weekend    AS BIT) AS is_weekend,
       CAST(is_us_holiday AS BIT) AS is_us_holiday
FROM LH_Silver.dbo.silver_date;

DROP TABLE IF EXISTS dbo.DimZone;
CREATE TABLE dbo.DimZone AS
SELECT zone_id AS zone_key, borough, zone_name, service_zone
FROM LH_Silver.dbo.silver_zones;

DROP TABLE IF EXISTS dbo.DimStation;
CREATE TABLE dbo.DimStation AS
SELECT station_id AS station_key,
       station_name,
       lat, lon,
       state,
       CAST(is_near_road  AS BIT) AS is_near_road,
       CAST(is_background AS BIT) AS is_background,
       CAST(has_pm25      AS BIT) AS has_pm25,
       CAST(has_no2       AS BIT) AS has_no2
FROM LH_Silver.dbo.silver_stations;

SELECT COUNT(*) AS days, MIN(date_key) AS d0, MAX(date_key) AS d1
FROM dbo.DimFX
WHERE date_key >= '2025-01-01' AND date_key < '2025-04-01';

SELECT 'DimDate' AS t, COUNT(*) AS n FROM dbo.DimDate
UNION ALL SELECT 'DimZone',    COUNT(*) FROM dbo.DimZone
UNION ALL SELECT 'DimStation', COUNT(*) FROM dbo.DimStation;

SELECT station_key, station_name, state, is_near_road, is_background, has_pm25, has_no2
FROM dbo.DimStation
ORDER BY station_key;