-- Stream Analytics Query for Rideau Canal Monitoring System
-- Processes sensor data in 5-minute tumbling windows
-- Calculates aggregations and safety status

WITH SensorData AS (
    SELECT
        CAST(deviceId AS NVARCHAR(MAX)) AS location,
        CAST(EventEnqueuedUtcTime AS DATETIME) AS timestamp,
        CAST(iceThickness AS FLOAT) AS iceThickness,
        CAST(surfaceTemperature AS FLOAT) AS surfaceTemperature,
        CAST(snowAccumulation AS FLOAT) AS snowAccumulation,
        CAST(externalTemperature AS FLOAT) AS externalTemperature
    FROM [iot-hub-input]
    WHERE iceThickness IS NOT NULL
        AND surfaceTemperature IS NOT NULL
        AND snowAccumulation IS NOT NULL
        AND externalTemperature IS NOT NULL
        AND deviceId IS NOT NULL
),

WindowedData AS (
    SELECT
        location,
        System.Timestamp() AS windowEnd,
        AVG(iceThickness) AS avgIceThickness,
        MIN(iceThickness) AS minIceThickness,
        MAX(iceThickness) AS maxIceThickness,
        AVG(surfaceTemperature) AS avgSurfaceTemperature,
        MIN(surfaceTemperature) AS minSurfaceTemperature,
        MAX(surfaceTemperature) AS maxSurfaceTemperature,
        MAX(snowAccumulation) AS maxSnowAccumulation,
        AVG(externalTemperature) AS avgExternalTemperature,
        COUNT(*) AS readingCount
    FROM SensorData
    GROUP BY 
        location,
        TumblingWindow(minute, 5)
),

SafetyStatus AS (
    SELECT
        location,
        windowEnd,
        avgIceThickness,
        minIceThickness,
        maxIceThickness,
        avgSurfaceTemperature,
        minSurfaceTemperature,
        maxSurfaceTemperature,
        maxSnowAccumulation,
        avgExternalTemperature,
        readingCount,
        CASE
            WHEN avgIceThickness >= 30 AND avgSurfaceTemperature <= -2 THEN 'Safe'
            WHEN avgIceThickness >= 25 AND avgSurfaceTemperature <= 0 THEN 'Caution'
            ELSE 'Unsafe'
        END AS safetyStatus
    FROM WindowedData
)

-- Output to Cosmos DB
SELECT
    location + '-' + CAST(CAST(windowEnd AS BIGINT) AS NVARCHAR(MAX)) AS id,
    location,
    windowEnd AS timestamp,
    avgIceThickness,
    minIceThickness,
    maxIceThickness,
    avgSurfaceTemperature,
    minSurfaceTemperature,
    maxSurfaceTemperature,
    maxSnowAccumulation,
    avgExternalTemperature,
    readingCount,
    safetyStatus
INTO [cosmos-db-output]
FROM SafetyStatus

-- Output to Blob Storage for archival
SELECT
    *
INTO [blob-storage-output]
FROM SafetyStatus

