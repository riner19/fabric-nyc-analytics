CREATE TABLE dbo.DimFX AS
SELECT
    date_key,
    rate_usd_per_eur,
    is_filled
FROM LH_Silver.dbo.silver_fx;