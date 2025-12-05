#!/bin/sh

. /arbor/external_programs/programs/ext_prog_ini_file.sh
. /arbor/external_programs/programs/volte_cdr_processor/path.ini

##########################################################
# Constant variables					 #
##########################################################

#INPUT PRODUCTION DIRECTORY#
USERNAME=$iFTP_USERNAME
PASSWORD=$iFTP_PASSWORD
IP_FROM=$iFTP_IP_ADDRESS
INPUT_DIR=$iFTP_DIRECTORY

#DESTINATION DIRECTORY#
DESTINATION_DIR=$INPUTPATH
#log directory
log_dir=$LOGPATH
log_name=$log_dir/FTP_PULL_`date +%Y%m%d%H%M%S`.log
done_dir=$INPUTDONEPATH

filePrefix=$filePrefix
##########################################################
# Constant variables					 #
# DO NOT EDIT!						 #
##########################################################

echo "DATE AND TIME OF TRANSFER:`date +%m/%d/%Y-%H:%M:%S` \n" | tee -a  $log_name
echo "" | tee -a  $log_name
echo "Starting FTP (Pull)  Input File ..............." | tee -a  $log_name
echo "" | tee -a  $log_name

#cd $IP_FROM
#rm ebg_nc_sendsms*.txt 

## 20160316 ##
ftp -v -n -di -t $IP_FROM << cmd
user $USERNAME $PASSWORD 
cd $INPUT_DIR
lcd $DESTINATION_DIR
prom off 
prompt off 
passive off 
pwd 
mget $filePrefix"*"

quit
cmd


if [ $? -ne 0 ]; then
  echo "FTP transfer failed!" | tee -a $log_name
  exit 1
fi

