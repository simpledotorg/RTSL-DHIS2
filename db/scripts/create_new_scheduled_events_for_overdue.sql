DO $$
DECLARE next_id INT;
BEGIN
    SELECT COALESCE(MAX(programstageinstanceid) + 1, 1) INTO next_id
    FROM programstageinstance;

    EXECUTE 'CREATE SEQUENCE programstageinstance_id_seq START WITH ' || next_id || ' INCREMENT BY 1;';
END $$;

WITH LatestEvent AS (
    SELECT 
        pi.trackedentityinstanceid,
        psi.programstageinstanceid,
        psi.executiondate,
        psi.programstageid,
        psi.programinstanceid,
        tei.organisationunitid,
        ROW_NUMBER() OVER (PARTITION BY psi.programinstanceid ORDER BY psi.executiondate DESC) AS rn
    FROM 
        programstageinstance psi
    INNER JOIN
	    programinstance pi ON pi.programinstanceid = psi.programinstanceid
    INNER JOIN 
        trackedentityinstance tei ON pi.trackedentityinstanceid = tei.trackedentityinstanceid
    WHERE 
        psi.deleted = FALSE
        AND psi.programstageid = (SELECT programstageid FROM programstage WHERE uid = 'anb2cjLx3WM')
),
OverdueInstances AS (
    SELECT 
        le.trackedentityinstanceid
    FROM 
        LatestEvent le
    WHERE 
        le.rn = 1 -- Latest event
        AND le.executiondate >= CURRENT_DATE - INTERVAL '366 days' -- Start date
        AND le.executiondate < CURRENT_DATE - INTERVAL '28 days' -- End date
),
InsertData AS (
    SELECT DISTINCT ON (oe.trackedentityinstanceid)
        oe.trackedentityinstanceid,
        oe.programinstanceid,
        oe.programstageid,
        oe.organisationunitid,
        oe.executiondate + INTERVAL '28 days' AS duedate -- Add 28 days to the executiondate
    FROM 
        LatestEvent oe
    WHERE 
        oe.trackedentityinstanceid IN (SELECT trackedentityinstanceid FROM OverdueInstances)
)
INSERT INTO programstageinstance (programstageinstanceid, created, lastupdated, lastsynchronized, programinstanceid, programstageid, organisationunitid, deleted, status, duedate, eventdatavalues)
SELECT
    nextval('programstageinstance_id_seq'),
    CURRENT_TIMESTAMP,
    CURRENT_TIMESTAMP,
    CURRENT_TIMESTAMP,
    id.programinstanceid,
    id.programstageid,
    id.organisationunitid,
    FALSE,
    'SCHEDULE',
    id.duedate,	
    '{}'::jsonb
FROM 
    InsertData id;

DROP SEQUENCE programstageinstance_id_seq;