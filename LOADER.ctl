LOAD DATA
infile "candidate_min.txt" 
BADFILE "/arbordata/external_programs/input/volte_cdr_processor/input_bad/candidate_min.bad" 
DISCARDFILE "/arbordata/external_programs/input/volte_cdr_processor/input_discard/candidate_min.dis"
APPEND
INTO TABLE dev_user.REFUND_VOLTE_IN_LIST1
FIELDS TERMINATED BY "," TRAILING NULLCOLS 
(
  MIN,
  CREATE_DATE DATE "YYYYMMDDHH24MISS",
  SERVICE_ID,
  TYPE_ID_USG,
  FILENAME CONSTANT "REFUND_KENAN-RATED_VOLTE_00004_20251003165902"
)
