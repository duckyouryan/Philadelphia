#!/usr/bin/env zsh
ipa=${1:?}
typeset -A conn
typeset -a order

add() {
	[[ -z $1 ]] && return
	if [[ -z ${conn[$1]:-} ]]; then
		conn[$1]=$2
		order+=($1)
	elif [[ ${conn[$1]} != *$2* ]]; then
		conn[$1]+=,$2
	fi
}

for line in ${(f)"$(idevice_id -l 2>/dev/null)"}; do
	if [[ $line == *Network* ]]; then add ${line%% *} net; else add ${line%% *} usb; fi
done
for line in ${(f)"$(idevice_id -n 2>/dev/null)"}; do
	add ${line%% *} net
done

if [[ -n ${UDID:-} ]]; then
	udid=$UDID
	[[ -z ${conn[$udid]:-} ]] && conn[$udid]=usb,net
elif (( ${#order} == 0 )); then
	echo "Устройства не найдены" >&2
	exit 1
elif (( ${#order} == 1 )); then
	udid=$order[1]
else
	for u in $order; do
		if [[ ${conn[$u]} == *usb* ]]; then
			udid=$u
			break
		fi
	done
	if [[ -z ${udid:-} ]]; then
		i=1
		for u in $order; do
			printf '%d) %s  [%s]\n' $i $u ${conn[$u]}
			(( i++ ))
		done
		read "n?Номер: "
		udid=${order[$n]:-}
		[[ -z $udid ]] && exit 1
	fi
fi

echo "Устройство: $udid [${conn[$udid]}]"

for mode in usb net; do
	[[ ${conn[$udid]} == *$mode* ]] || continue
	flag=()
	[[ $mode == net ]] && flag=(-n)
	ideviceinstaller -u $udid $flag install $ipa && exit 0
done
exit 1
