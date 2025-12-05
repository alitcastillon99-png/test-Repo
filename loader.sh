#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

#####################################################################################################################
# This program handles the loading and conversion of candidate VoLTE cdrs before pushing to project patric program  #
#									                                          										#
# Author: Alexis Castillon           			                              										#
# Date: 08/01/2025                                                      	  										#
#####################################################################################################################

. /arbor/external_programs/programs/volte_cdr_processor/path.ini
. /arbor/external_programs/programs/ext_prog_ini_file.sh

#DB PASSWORD#



#BCV DB#
export BCV_USERID=$PROD_CUSTUSER
export BCV_PASSWD=$PROD_CUSTPWD
export BCV_CUST_DB=$PROD_CUSTDB

export PROGPATH=$PROGPATH
export LOCKNAME=$LOCKFILE
export LOGFOLDER=$LOGPATH
export OUTFOLDER=$OUTPUTPATH
export DONEFOLDER=$DONEPATH
export INPUTPATH=$INPUTPATH
export INPUTDONEPATH=$INPUTDONEPATH
export INPUTFILE_RENAMER=$INPUTFILE_RENAMER
export VAS_CHARGER_API=$VAS_CHARGER_API

PATH=$PATH:/arbor/external_programs/programs/volte_cdr_processor
readonly RUN_START_TS="$(date +%Y%m%d%H%M%S)"
readonly RUN_START_DAY="${RUN_START_TS:0:8}"
readonly tstamp="$RUN_START_DAY"

timestamp() {
	date +%Y%m%d%H%M%S
}

export OUTFILE=$OUTFILE
export OUTFILEONE=$OUTFILEONE
export OUTFILETWO=$OUTFILETWO

##CONVERTED INPUT FILENAME##
export STDINPUTFILE=$PROGPATH/candidate_min.txt

##LOGS FILENAME##
export LOGFILENAME="${LOGFOLDER}/load_file_${RUN_START_TS}.log"
export LOGFILENAME4="${LOGFOLDER}/truncate_${RUN_START_TS}.log"
export LOGFILENAME5="${LOGFOLDER}/update_masterlist_${RUN_START_TS}.log"
export LOGFILE="${LOGFOLDER}/generate_report_${RUN_START_TS}.log"

export VAR1=${1:-}


for dir in "$LOGFOLDER" "$OUTFOLDER" "$DONEFOLDER" "$INPUTDONEPATH" "$BADFILEPATH" "$DISCARDFILEPATH" "$INPUTPATH"; do
	mkdir -p "$dir"
done

log() {
	local message="${1:-}"
	if [[ -z "$message" ]]; then
		echo "" | tee -a "$LOGFILE"
	else
		echo "$message" | tee -a "$LOGFILE"
	fi
}

log_section() {
	local header="${1:-}"
	log ""
	log "================================================================================"
	[[ -n "$header" ]] && log "$header"
	log "================================================================================"
}

run_sql_script() {
	local script="${1:?SQL script name required}"
	local log_target="${2:?Log file required}"
	local prompt_msg="${3:-Executing SQL script...}"

	if [[ -f "$LOCKFILE" ]]; then
		log "Lock file $LOCKFILE exists. Skipping $script to avoid overlap."
		return 1
	fi

	touch "$LOCKFILE"
	echo "Start connecting database $tstamp" >> "$log_target"

	sqlplus -s "$BCV_USERID/$BCV_PASSWD@$BCV_CUST_DB" <<THEEND | tee -a "$log_target"
set echo off
set serveroutput on size unlimited
PROMPT $prompt_msg
@$PROGPATH/$script
THEEND

	rm -f "$LOCKFILE"
}

############ Display Footer 
file_renamer_footer() {
	(
		cd "$PROGPATH" || return
		pwd
		{
			printf ' bye\n'
			printf 'EOF\n'
			printf 'echo DONE\n'
		} >> "$INPUTFILE_RENAMER"

		chmod 777 ./*
		log ""
		log "Renaming Input File ..............."
		log ""
		"$INPUTFILE_RENAMER" | tee -a "$LOGFILE"
		rm -f "$INPUTFILE_RENAMER"
	)
}

delete_lockfile ()
{
	#remove lock file#
	rm -f "$LOCKFILE"
}


check_oraerror ()
{
	#checking of oracle error
	grep "ORA-" $LOGPATH/$LOGFILENAME1 >  /dev/null 2>&1
		
	if [ $? -eq 0 ];then
		echo "\nOracle Error Encountered. \nKindly check the log file: $LOGPATH/$LOGFILENAME1" | tee -a $LOGPATH/$LOGFILENAME1
		
		#delete process lockfile#
		delete_lockfile
	fi
}

 pull_input_file () {

	if [[ -f "$LOCKFILE" ]]; then
		log "Kindly check lock file: $LOCKFILE in path: $PROGPATH if it exists."
		return
	fi

	(
		cd "$PROGPATH" || return
		log "START PROCESSING INPUT FILE TRANSFER."
		./pull_ftp.sh | tee -a "$LOGFILE"
	)
}

drop_table() {
	run_sql_script "drop_table.sql" "$LOGFILENAME4" "Proceeds drop of reference tables..."
}

create_table() {
	run_sql_script "create_table.sql" "$LOGFILENAME4" "Proceeds creation of reference tables..."
}

process_mastertbl_partition () {
	run_sql_script "add_mastertbl_partition.sql" "$LOGFILE" "Proceeds adding master table partition ..."
}


set_fname_inctrl () {
  local infile_name="$1"

  echo "infile_name: $infile_name"

  if echo "$infile_name" | grep -q '^REFUND_OCS'; then

    CONTROL_CONTENT=$(cat <<EOF
LOAD DATA
infile 'candidate_min.txt' 
BADFILE '/arbordata/external_programs/input/volte_cdr_processor/input_bad/candidate_min.bad' 
DISCARDFILE '/arbordata/external_programs/input/volte_cdr_processor/input_discard/candidate_min.dis'
APPEND
INTO TABLE dev_user.REFUND_VOLTE_IN_LIST
FIELDS TERMINATED BY "," TRAILING NULLCOLS 
(
  MIN,
  SERVICE_ID,
  DAYS,
  CREATE_DATE DATE "YYYYMMDDHH24MISS",
  PROCESS_DATE DATE "YYYYMMDDHH24MISS",  
  AMOUNT,
  PACKAGE_ID,
  COMPONENT_ID,
  FILENAME CONSTANT "$infile_name"
)
EOF
)

  elif echo "$infile_name" | grep -q '^REFUND_KENAN'; then

    CONTROL_CONTENT=$(cat <<EOF
LOAD DATA
infile 'candidate_min.txt' 
BADFILE '/arbordata/external_programs/input/volte_cdr_processor/input_bad/candidate_min.bad' 
DISCARDFILE '/arbordata/external_programs/input/volte_cdr_processor/input_discard/candidate_min.dis'
APPEND
INTO TABLE dev_user.REFUND_VOLTE_IN_LIST1
FIELDS TERMINATED BY "," TRAILING NULLCOLS 
(
  MIN,
  CREATE_DATE DATE "YYYYMMDDHH24MISS",
  SERVICE_ID,
  TYPE_ID_USG,
  FILENAME CONSTANT "$infile_name"
)
EOF
)

  fi
}


truncate_table() {
  sqlplus -s "$BCV_USERID/$BCV_PASSWD@$BCV_CUST_DB" <<EOF | tee -a "$LOGFILENAME4"
    SET HEAD OFF
    SET PAGESIZE 0
    SET TAB OFF
    SET FEED OFF
    TRUNCATE TABLE REFUND_VOLTE_IN_LIST;
	TRUNCATE TABLE REFUND_VOLTE_IN_LIST1;
    EXIT
EOF
}


load_list () {

	cd "$PROGPATH" || return

	log_section "START EXECUTING UPDATE BATCH STATEMENTS"

	if ! truncate_table; then
		log "Truncate failed."
		return 1
	fi

	log "Truncate was successful."

	./inputfile_renamer_creator.sh

	if [[ -f "$LOCKFILE" ]]; then
		log "Lock file $LOCKFILE exists. Skipping sqlldr execution."
		return 1
	fi

	local filename="${1:?Input filename is required}"

	set_fname_inctrl "$filename"
	echo "$CONTROL_CONTENT" > "$CTRLFILE"

	cp "$INPUTPATH/$filename" "$INPUTDONEPATH/$filename"
	mv -f "$INPUTPATH/$filename" "$STDINPUTFILE"

	printf 'rename %s %s_%s.done\n' "$filename" "$filename" "$(timestamp)" >> "$INPUTFILE_RENAMER"

	touch "$LOCKFILE"
	local start_msg end_msg
	start_msg="$(date "+[%m-%d-%y %H:%M:%S]  Start sqlldr")"
	end_msg="$(date "+[%m-%d-%y %H:%M:%S]  End sqlldr")"

	echo "$start_msg" | tee -a "$LOGFILENAME"
	sqlldr "$BCV_USERID/$BCV_PASSWD@$BCV_CUST_DB" control="$CTRLFILE" log="$LOGPATH/sqlload_$(timestamp).log" errors=10000000 skip=0
	echo "$end_msg" | tee -a "$LOGFILENAME"
	rm -f "$LOCKFILE"
}


process_update_masterlist() {
	local file_pattern="${1:?File pattern required}"

	case "$file_pattern" in
		REFUND_OCS*)
			sqlplus -s "$BCV_USERID/$BCV_PASSWD@$BCV_CUST_DB" <<EOF | tee -a "$LOGFILENAME5"
    SET HEADING OFF
    SET PAGESIZE 0
    SET TAB OFF
    SET FEEDBACK OFF
    WHENEVER SQLERROR EXIT SQL.SQLCODE

    INSERT INTO DEV_USER.VAS_CHARGER_INPUT_LIST 
    with v0 as (
				select distinct * from REFUND_VOLTE_IN_LIST tvil)
SELECT
		(select max(ref_no) from DEV_USER.VAS_CHARGER_INPUT_LIST) + rownum,
		rvil.MIN,
		rvil.SERVICE_ID,
		rvil.CREATE_DATE,
		rvil.PROCESS_DATE,
		rvil.FILENAME,
		s.PARENT_ACCOUNT_NO,
		s.SUBSCR_NO,
		60800001,
        case    when ut.TAX_CLASS =  105 then 53800500 --'12percentComponent'
                when ut.TAX_CLASS =  106 then 53800500 --'10percentComponent'
                when ut.TAX_CLASS =  108 then 53800500 --'7.2percentComponent'
        end,
      rvil.AMOUNT,
      NULL
    FROM v0 rvil
    INNER JOIN ARBOR.CUSTOMER_ID_EQUIP_MAP ciem
      ON ciem.EXTERNAL_ID = rvil.MIN
    INNER JOIN ARBOR.SERVICE s
      ON s.SUBSCR_NO = ciem.SUBSCR_NO
     AND s.SUBSCR_NO_RESETS = ciem.SUBSCR_NO_RESETS
    INNER JOIN ARBOR.SERVICE_STATUS ss
      ON ss.SUBSCR_NO = s.SUBSCR_NO
     AND ss.SUBSCR_NO_RESETS = s.SUBSCR_NO_RESETS
     AND ss.INACTIVE_DT IS NULL
     inner join ARBOR.USAGE_TYPES ut
     on ut.TYPE_ID_USG = rvil.PACKAGE_ID;

    COMMIT;
    EXIT;
EOF
			log "Processing REFUND_OCS..."
			;;
		REFUND_KENAN*)
			sqlplus -s "$BCV_USERID/$BCV_PASSWD@$BCV_CUST_DB" <<EOF | tee -a "$LOGFILENAME5"
    SET HEADING OFF
    SET PAGESIZE 0
    SET TAB OFF
    SET FEEDBACK OFF
    WHENEVER SQLERROR EXIT SQL.SQLCODE

INSERT INTO DEV_USER.VAS_CHARGER_INPUT_LIST
with v0 as (
select distinct rvil.min,rvil.service_id, rvil.type_id_usg,rvil.create_date,rvil.filename, ciem.subscr_no, ciem.subscr_no_resets, s.parent_account_no, cpc.component_id, p.element_id,
dense_rank () over (partition by ciem.external_id order by ciem.active_date desc, ciem.inactive_date nulls first) as ciem_rank,
dense_rank () over (partition by ciem.external_id order by s.service_active_dt desc, s.service_inactive_dt nulls first) as s_rank,
dense_rank () over (partition by p.parent_subscr_no order by p.product_active_dt desc,cpc.inactive_dt nulls first,cce.inactive_dt nulls first, p.view_id desc) as p_rank
from		dev_user.refund_volte_in_list1 rvil
inner join 	arbor.customer_id_equip_map ciem
			on ciem.external_id = rvil.min
inner join 	arbor.service s
			on s.subscr_no = ciem.subscr_no
			and s.subscr_no_resets = ciem.subscr_no_resets
			and s.display_external_id_type = ciem.external_id_type
inner join 	arbor.service_status ss
			on ss.subscr_no = s.subscr_no
			and ss.subscr_no_resets = s.subscr_no_resets
			and ss.inactive_dt is null
inner join  arbor.cmf_package_component cpc
			on cpc.parent_account_no = s.parent_account_no
			and cpc.parent_subscr_no = s.subscr_no
			and cpc.parent_subscr_no_resets = s.subscr_no_resets 
inner join 	arbor.cmf_component_element cce
			on cce.component_inst_id = cpc.component_inst_id
			and cce.component_inst_id_serv = cpc.component_inst_id_serv
inner join 	arbor.product p
			on p.parent_account_no = cpc.parent_account_no
			and p.tracking_id = cce.association_id
			and p.tracking_id_serv = cce.association_id_serv
			and cce.association_type in (0, 1)
inner join 	arbor.component_definition_values cdv
			on cdv.component_id = p.component_id
inner join 	dev_user.custom_msf2 cm2
			on cm2.component_id = p.component_id
			and cm2.component_id is not null
			and cm2.msf_amount is not null --and ciem.EXTERNAL_ID = '09088116018'
),
v1 as (
select		* 
from 		v0
where 		v0.ciem_rank = 1 and v0.s_rank = 1 and p_rank =1 --order by min asc
),
v2 as (
select		distinct 
			rvil.*, ru.fixed_charge_amt, ru.add_fixed_amt, ru.add_unit_rate, ru.add_implied_decimal, ru.add_unit_rate / 100000 as rate
from		arbor.customer_id_equip_map ciem
inner join  v1 rvil 
			on rvil.min = ciem.external_id 	
inner join	arbor.usage_types ut 
			on ut.type_id_usg = rvil.type_id_usg --3126005--3126067 --this is the KUT
inner join	arbor.descriptions d 
			on ut.description_code = d.description_code
inner join	arbor.usage_type_groups utg 
			on utg.type_id_usg = ut.type_id_usg
inner join	arbor.product_elements pe 
			on utg.type_group_usg = pe.type_group_usg and pe.element_id = rvil.element_id --10100861--14212900 --
inner join	arbor.rate_usage ru 
			on ru.type_id_usg = ut.type_id_usg and ru.component_id = rvil.component_id-- 54308033
			and ru.INACTIVE_DT is null
inner join	arbor.jurisdictions ju 
			on ru.jurisdiction = ju.jurisdiction
inner join	arbor.descriptions jd 
			on ju.description_code = jd.description_code
inner join	arbor.usage_jurisdiction uj 
			on ju.jurisdiction = uj.jurisdiction
inner join	arbor.point_class_values pcv 
			on pcv.point_class = uj.point_class_target
inner join	arbor.usage_points up 
			on up.point_class = uj.point_class_target and up.point_class = pcv.point_class--216343
			and up.point = rvil.service_id --and rvil.min = '09399020408'
)
select
			(select max(ref_no) from dev_user.vas_charger_input_list) + rownum,
			rvil.min,
			rvil.service_id,
			rvil.create_date,
			sysdate as process_date,
			rvil.filename,
			rvil.parent_account_no,
			rvil.subscr_no,
			60800001,
			case    when ut.tax_class =  105 then 53800500 --'12percentComponent'
					when ut.tax_class =  106 then 53800500 --'10percentComponent'
					when ut.tax_class =  108 then 53800500 --'7.2percentComponent'
			end,
			rvil.rate,
			null
from 		v2 rvil
inner join 	arbor.usage_types ut
			on ut.type_id_usg = rvil.type_id_usg
			;

    COMMIT;
    EXIT;
EOF
			log "Processing REFUND_KENAN..."
			;;
		*)
			log "Invalid option: $file_pattern"
			return 1
			;;
	esac
}


process_update_masterlist_test() {


  
  

  if [[ $? -ne 0 ]]; then
    echo "SQL execution failed. Check logs for details." >> "$LOGFILENAME5"
  else
    echo "Masterlist update completed successfully." >> "$LOGFILENAME5"
  fi
}


load_ocs_rated_accts () {

	local ocs_pattern="${filePrefix}_${ocsPrefix}*"
	local -a ocs_files=()

	shopt -s nullglob
	ocs_files=( "$INPUTPATH"/$ocs_pattern )
	shopt -u nullglob

	if [[ ${#ocs_files[@]} -eq 0 ]]; then
		log "No OCS files found for pattern $ocs_pattern"
		return 0
	fi

	for file_path in "${ocs_files[@]}"; do
		local name
		name="$(basename "$file_path")"
		log "Processing OCS file $name"
		load_list "$name"
		process_update_masterlist "$name"
	done
}

load_kenan_rated_accts () {

	local kenan_pattern="${filePrefix}_${kenanPrefix}*"
	local -a kenan_files=()

	shopt -s nullglob
	kenan_files=( "$INPUTPATH"/$kenan_pattern )
	shopt -u nullglob

	if [[ ${#kenan_files[@]} -eq 0 ]]; then
		log "No Kenan files found for pattern $kenan_pattern"
		return 0
	fi

	for file_path in "${kenan_files[@]}"; do
		local name
		name="$(basename "$file_path")"
		log "Processing Kenan file $name"
		load_list "$name"
		process_update_masterlist "$name"
	done
}

execute_vas_charger_api () {

	log_section "Calling KENAN VAS_CHARGER API..."

	(
		cd "$VAS_CHARGER_API" || return
		./run_VAS_CHARGER | tee -a "$LOGFILE"
	)

	log "END OF VAS CHARGER API: $(timestamp)"
}


run_extract() {

#CALL pull_input_file file/s will be pulled in /arbordata/usage/remote/ready
	pull_input_file
	
#CALL drop_table and create_table
	#drop_table
	#create_table

##TODO	
##To process REFUND OCS rated
##get input file with REFUND_OCS_Rated prefix
##Load file in the Project Patric Temp table
##Call Project Patric NRC creator
##Generate process report

##CALL process_mastertbl_partition
	process_mastertbl_partition

##CALL load_ocs_rated_accts
#load_ocs_rated_accts

##CALL load_kenan_rated_accts
load_kenan_rated_accts


#CALL KENAN VAS_CHARGER API	
#execute_vas_charger_api

	log_section "run_extract completed"
}

###START
run_extract
