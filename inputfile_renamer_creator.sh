#!/bin/sh

. /arbor/external_programs/programs/ext_prog_ini_file.sh
. /arbor/external_programs/programs/loader_drop5/path.ini

##########################################################
# Constant variables					 #
##########################################################
#INPUT PRODUCTION DIRECTORY#
USERNAME=$iFTP_USERNAME
PASSWORD=$iFTP_PASSWORD
IP_FROM=$iFTP_IP_ADDRESS
INPUT_DIR=$iFTP_DIRECTORY

pwd
###############################
print "#!/usr/bin/ksh" > $INPUTFILE_RENAMER
print "ftp -v -n -di -t $IP_FROM << -EOF" >> $INPUTFILE_RENAMER
print "user $USERNAME $PASSWORD" >> $INPUTFILE_RENAMER
print " cd $INPUT_DIR" >> $INPUTFILE_RENAMER
print " prom off" >> $INPUTFILE_RENAMER
print " prompt off" >> $INPUTFILE_RENAMER
print " passive off" >> $INPUTFILE_RENAMER

#pwd
###############################
#print "#!/usr/bin/ksh" > $INPUTFILE_RENAMER
#print "sftp -v $USERNAME@$IP_FROM << -EOF" >> $INPUTFILE_RENAMER
#print " cd $INPUT_DIR" >> $INPUTFILE_RENAMER
#print " prom off" >> $INPUTFILE_RENAMER
#print " prompt off" >> $INPUTFILE_RENAMER
#print " passive off" >> $INPUTFILE_RENAMER
