#!/bin/bash

function mnt(){
  echo "MOUNTING"
  sudo mount -t proc /proc ${2}proc
  sudo mount -t sysfs /sys ${2}sys
  sudo mount -o bind /dev ${2}dev
  sudo mount -o bind /dev/pts ${2}dev/pts
  sudo mount -t tmpfs /tmpfs ${2}tmp
  sudo chroot ${2}
}

function umnt() {
   echo "UNMOUNTING"
   sudo umount ${2}proc
   sudo umount ${2}sys
   sudo umount ${2}dev/pts
   sudo umount ${2}dev
   sudo umount ${2}tmp
}

if [ "$1" == "-m" ] && [ -n "$2" ] ;
then
   mnt $1 $2
elif [ "$1" == "-u" ] && [ -n "$2" ];
then
   umnt $1 $2
fi


