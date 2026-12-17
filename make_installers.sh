#!/bin/bash
# Feb 2025, let's build sd card images instead of using zip files!
#
# globals
LOOP=""
WD=$(pwd)
trap cleanup SIGINT
mkdir -p tmp

cleanup() {
echo "Running cleanup"
cd ${WD}
sudo umount -q mnt
if [ $? = 0 ]
then
	sudo losetup -d ${LOOP}
fi
rm sd-base.img
}


new_image () {
if [ ! -e sd-base.img ]
then
	dd if=/dev/zero of=sd-base.img bs=1M count=256
	sudo sfdisk sd-base.img < sd.fdisk
	LOOP=$(sudo losetup -f)
	sudo losetup -P ${LOOP} sd-base.img 
	PART="${LOOP}p1"
	sudo mkfs.vfat -F 32 ${PART}
	sudo losetup -d ${LOOP}
fi
LOOP=$(sudo losetup -f)
PART="${LOOP}p1"
cp sd-base.img sd.img
sudo losetup -P ${LOOP} sd.img 

mkdir -p mnt
ID=${UID}
sudo mount -o user,uid=${ID} ${PART} mnt
}

add_uboot() {
UBOOT=$1
get_asset https://github.com/gtxaspec/ingenic-u-boot-xburst1/releases/download/uboot-xb1-2025-09-11/${UBOOT}
sudo dd if=${WD}/tmp/${UBOOT} of=${LOOP} bs=512 seek=34 #add mmc recovery
rm ${UBOOT}
}

get_asset () {
TWD=$(pwd)

# If you need a previous release, add "-d yesterday" or similar to the next line
DAY=$(date +%Y-%m-%d)
FILE=$(echo $1 | sed "s|releases/latest/download|releases/download/firmware-${DAY}|")
FILE=$1
B=$(basename $FILE)
if [ ! -e ${WD}/tmp/${B} ]
then
	cd ${WD}/tmp
	wget -q $FILE
	if [ $? != 0 ] || [ ! -s ${B} ]
	then
		echo "Couldn't download $1"
		exit
	fi
	cd ${TWD}
fi
cp ${WD}/tmp/${B} .
}

close_image () {
ls -lR mnt
sudo umount -q mnt
sync
sudo losetup -d ${LOOP}
}
# cleanup past tasks
rm -rf mnt

do_noorio_t110() {
echo "#################### Noorio T110"
WD=$(pwd)
new_image
cd ${WD}/mnt
unzip -o ../assets/noorio.zip
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-noorio_t110_t41nq_gc4023_aic8800d.bin
md5sum thingino-noorio_t110_t41nq_gc4023_aic8800d.bin > thingino-noorio_t110_t41nq_gc4023_aic8800d.bin.md5
cd ${WD}
close_image
zip -o noorio-t110-and-t120/noorio-t110.zip sd.img
rm sd.img
}

do_noorio_t120() {
echo "#################### Noorio T120"
WD=$(pwd)
new_image
cd ${WD}/mnt
unzip -o ../assets/noorio.zip
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-noorio_t120_t41nq_gc8613_aic8800d.bin
md5sum thingino-noorio_t120_t41nq_gc8613_aic8800d.bin > thingino-noorio_t120_t41nq_gc8613_aic8800d.bin.md5
cd ${WD}
close_image
zip -o noorio-t110-and-t120/noorio-t120.zip sd.img
rm sd.img
}

do_wyze_v2() {
echo " ################### Let's create a Wyze V2 install image"
WD=$(pwd)
new_image
cd ${WD}/tmp
#get_asset https://github.com/gtxaspec/wyze-neos-upgrade/actions/runs/13273116581/artifacts/2574761777 -O installer.zip
unzip -o ../assets/wz-neos-upgrader.zip 
cd ${WD}/mnt
cp ${WD}/tmp/uImage.lzma-t20 factory_ZMC6tiIDQN
cp ${WD}/assets/demo.bin .
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_cam2_t20x_jxf22_rtl8189ftv.bin
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_cam2_t20x_jxf23_rtl8189ftv.bin
cd ${WD}
close_image
zip -o wyze-cam-2/wyze-cam-2-sd.zip sd.img
rm sd.img
}

do_wyze_v3() {
echo " ################### Let's create a Wyze V3 install image"
new_image
cd ${WD}/tmp
unzip -o ../assets/wz-neos-upgrader.zip 
cd ${WD}/mnt
cp ${WD}/tmp/uImage.lzma-t31 factory_t31_ZMC6tiIDQN
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_cam3_t31al_gc2053_atbm6031.bin
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_cam3_t31x_gc2053_atbm6031.bin
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_cam3_t31x_gc2053_rtl8189ftv.bin
cd ${WD}
close_image
zip -o wyze-cam-3/wyze-cam-3-sd.zip sd.img
rm sd.img
}

do_wyze_v4() {
echo " ################### Let's create a Wyze V4 install image"
new_image
cd ${WD}/mnt
cp ../assets/factory_wcv4_uvc .
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_cam4_t41nq_os04d10_atbm6062s.bin
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_cam4_t41nq_gc4653_atbm6062s.bin
cd ${WD}
close_image
zip -o wyze-cam-4/wyze-cam-4-sd.zip sd.img
rm sd.img
}

do_wyze_pan_v3() {
echo " ################### Let's create a Wyze V4 install image"
new_image
cd ${WD}/mnt
cp ../assets/factory_wyzepan3_uvc .
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_campan3_t31x_gc2053_atbm6031.bin
mkdir voice
cd voice
unzip ${WD}/assets/panv3-voice-card.zip
cd ${WD}
close_image
zip -o wyze-cam-pan-v3/wyze-cam-pan-v3-sd.zip sd.img
rm sd.img
}

do_aobocam_a12() {
echo  "Let's create an Aobocam A12 install image"
new_image
cd ${WD}/mnt
mkdir thingino
cp ${WD}/assets/busybox-mipsel-linux-gnu thingino/busybox
cp ${WD}/assets/aobocam-a12-factory.sh t23_prod_eth_test
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-aobocam_a12_t23dl_jxh63p_txw901u.bin
mv thingino-aobocam_a12_t23dl_jxh63p_txw901u.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23dl_msc0.bin
close_image
zip -o aobocam-a12/aobocam-a12-sd.zip sd.img
rm sd.img
}

do_wuuk_y0510() {
echo  "Let's create a Wuuk Y0510 install image"
new_image
cd ${WD}/mnt
mkdir FACTORY
cd FACTORY
cp ${WD}/assets/wuuk-y0510-factory.sh factory_install.sh
cd ${WD}/mnt/
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wuuk_y0510_t31x_sc401ai_ssv6158.bin
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wuuk_y0510_t31x_sc4336p_ssv6158.bin
cd ${WD}
close_image
zip -o wuuk-y0510/wuuk-y0510-sd.zip sd.img
rm sd.img
}

do_wuuk_y0910() {
echo  "Let's create a Wuuk Y0510 install image"
new_image
cd ${WD}/mnt
mkdir FACTORY
cd FACTORY
cp ${WD}/assets/wuuk-y0910-factory.sh factory_install.sh
cd ${WD}/mnt/
cp /tmp/thingino-wuuk_y0910_t41nq_sc4336p_atbm6031.bin autoupdate-full.bin
cd ${WD}
close_image
zip -o wuuk-y0910/wuuk-y0910-sd.zip sd.img
rm sd.img
}

do_wuuk_y0310() {
echo " ################### Let's create a Wuuk Y0310 install iomage"
new_image
cd ${WD}/mnt
mkdir FACTORY
cd FACTORY
cp ${WD}/assets/wuuk-y0310-factory.sh factory_install.sh
cd ${WD}/mnt/
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wuuk_y0310_t31x_sc401ai_ssv6158.bin
cd ${WD}
close_image
zip -o wuuk-y0310/wuuk-y0310-sd.zip sd.img
rm sd.img
}

do_aosu_c5l() {
echo " ############### Let's create a AOSU image #####"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-aosu_c5l_t31l_sc3336_rtl8188ftv.bin
mv thingino-aosu_c5l_t31l_sc3336_rtl8188ftv.bin autoupdate-full.bin
cp autoupdate-full.bin FIRMWARE_C5L_F.bin
cd ${WD}
add_uboot u-boot-isvp_t31_msc0.bin
close_image
zip -o aosu-c5l/aosu-c5l-t31.zip sd.img
rm sd.img
}



do_wansview_g6() {
echo " ################### Let's create Wansview G6 2.4ghz install images"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wansview_g6_t31l_sc2336_atbm6012b.bin
mv thingino-wansview_g6_t31l_sc2336_atbm6012b.bin autoupdate-full.bin
add_uboot u-boot-isvp_t31_msc0.bin
cd ${WD}
close_image
zip -o wansview-g6/wansview-g6-2.4ghz-sd.zip sd.img
rm sd.img


echo " ####### Annnnnd the dual band...."
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wansview_g6_t31l_sc2336_ssv6256p.bin
mv thingino-wansview_g6_t31l_sc2336_ssv6256p.bin autoupdate-full.bin
add_uboot u-boot-isvp_t31_msc0.bin
cd ${WD}
close_image
zip -o wansview-g6/wansview-g6-dualband-sd.zip sd.img
rm sd.img
}


do_gncc_gc2() {
echo " ################### GNCC GC2 T23"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-gncc_gc2_t23n_sc2336_atbm6012bx.bin
mv thingino-gncc_gc2_t23n_sc2336_atbm6012bx.bin autoupdate-full.bin
add_uboot u-boot-isvp_t23n_msc0.bin
cd ${WD}
close_image
zip -o gncc-gc2/gncc-gc2-t23n-sc2336-atbm6012bx.zip sd.img
rm sd.img
}

do_wansview_w7() {
echo " ################### Let's create Wansview W7/Galayou Y4 install images"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-galayou_y4_t23n_sc2336_atbm6062.bin
mv thingino-galayou_y4_t23n_sc2336_atbm6062.bin v4_all.bin
add_uboot u-boot-isvp_t23n_msc0.bin
cd ${WD}
close_image
zip -o wansview-w7/wansview-w7-t23-atbm6062-sd.zip sd.img
rm sd.img

new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-galayou_y4_t23n_sc2336_atbm6062cu.bin
mv thingino-galayou_y4_t23n_sc2336_atbm6062cu.bin v4_all.bin
add_uboot u-boot-isvp_t23n_msc0.bin
cd ${WD}
close_image
zip -o wansview-w7/wansview-w7-t23-atbm6062cu-sd.zip sd.img
rm sd.img


new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wansview_w7_t31l_sc2336_atbm6012b.bin
mv thingino-wansview_w7_t31l_sc2336_atbm6012b.bin v4_all.bin
add_uboot u-boot-isvp_t31_msc0_lite.bin

cd ${WD}
close_image
zip -o wansview-w7/wansview-w7-t31-atbm6012bsd.zip sd.img
rm sd.img
}


do_cinnado_d1() {
echo " ################### Let's create Cinnado D1 images"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-cinnado_d1_t23n_sc2331_atbm6012bx.bin
mv thingino-cinnado_d1_t23n_sc2331_atbm6012bx.bin autoupdate-full.bin
cp autoupdate-full.bin v4_all.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o cinnado-d1/cinnado-d1-t23n-atbm6012bx.zip sd.img
rm sd.img

new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-cinnado_d1_t31l_sc2336_atbm6031.bin
mv thingino-cinnado_d1_t31l_sc2336_atbm6031.bin v4_all.bin
cd ${WD}
close_image
zip -o cinnado-d1/cinnado-d1-t31l-atbm6031.zip sd.img
rm sd.img

new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-cinnado_d1_t31l_sc2336_atbm6031x.bin
mv thingino-cinnado_d1_t31l_sc2336_atbm6031x.bin v4_all.bin
cd ${WD}
close_image
zip -o cinnado-d1/cinnado-d1-t31l-atbm6031x.zip sd.img
rm sd.img
}

do_wyze_cp1() {
echo " ################### Let's create a Wyze Cam Pan V1 installer"
WD=$(pwd)
new_image
cd ${WD}/mnt
cp ${WD}/tmp/uImage.lzma-t20 factory_ZMC6tiIDQN
cp ${WD}/assets/demo.bin .
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_campan1_t20x_jxf22_rtl8189etv.bin
mv thingino-wyze_campan1_t20x_jxf22_rtl8189etv.bin autoupdate-full.yay
cd ${WD}
close_image
zip -o wyze-cam-pan-v1/wyze-cam-pan-v1-sd.zip sd.img
rm sd.img
}

do_wyze_cp2() {
echo " ################### Let's create a Wyze Cam Pan V2 instllaer"
WD=$(pwd)
new_image
cd ${WD}/mnt
cp ${WD}/tmp/uImage.lzma-t31 factory_t31_ZMC6tiIDQN
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-wyze_campan2_t31x_gc2053_atbm6031.bin
mv thingino-wyze_campan2_t31x_gc2053_atbm6031.bin autoupdate-full.yay
cd ${WD}
close_image
zip -o wyze-cam-pan-v2/wyze-cam-pan-v2-sd.zip sd.img
rm sd.img
}

do_sonoff_slim_gen2() {
echo " ################### Let's create a Sonoff Slim Gen2 installer"
WD=$(pwd)
new_image
cd ${WD}/mnt
cp ${WD}/assets/sonoff-slim-gen2-install.sh start_sfproducttest.sh
touch sfproducttest

get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-sonoff_s2_t23n_sc2336_atbm6012bx.bin
mv thingino-sonoff_s2_t23n_sc2336_atbm6012bx.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o sonoff-slim-gen-2/sonoff-slim-gen-2-sd.zip sd.img
rm sd.img
}

do_sonoff_pt2() {
echo " ################### Let's create a Sonoff PT2 installer"
WD=$(pwd)
new_image
cd ${WD}/mnt
cp ${WD}/assets/sonoff-slim-gen2-install.sh start_sfproducttest.sh
touch sfproducttest

get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-sonoff_pt2_t23n_sc2336p_atbm6012bx.bin
mv thingino-sonoff_pt2_t23n_sc2336p_atbm6012bx.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o sonoff-pt2/sonoff-pt2-sd.zip sd.img
rm sd.img
}

do_sonoff_outdoor_b1p() {
echo " ################### Let's create a Sonoff Outdoor B1P installer"
WD=$(pwd)
new_image
cd ${WD}/mnt
cp ${WD}/assets/sonoff-slim-gen2-install.sh start_sfproducttest.sh
touch sfproducttest

get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-sonoff_b1p_t23n_sc2336_atbm6012bx.bin
mv thingino-sonoff_b1p_t23n_sc2336_atbm6012bx.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o sonoff-outdoor-b1p/sonoff-outdoor-b1p-sd.zip sd.img
rm sd.img
}

do_jooan_q3r() {
echo " ################### Let's create Jooan Q3R Installers"
echo " #### Altobeam"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-jooan_q3r_t23n_sc1a4t_eth+atbm6012bx.bin
mv thingino-jooan_q3r_t23n_sc1a4t_eth+atbm6012bx.bin  autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
#add mmc recovery
close_image
zip -o jooan-q3r/jooan-q3r-u-altobeam-6012bx.zip sd.img
rm sd.img
}

do_jooan_a2r_u() {
echo " ################### Let's create Jooan A2R-U Installers"
echo " #### Altobeam"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-jooan_a2r_t23n_sc1a4t_atbm6012bx.bin
mv thingino-jooan_a2r_t23n_sc1a4t_atbm6012bx.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
#add mmc recovery
close_image
zip -o jooan-a2r-u/jooan-a2r-u-altobeam-6012bx.zip sd.img
rm sd.img

echo " #### SSV"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-jooan_a2r_t23n_sc1a4t_ssv6355.bin
mv thingino-jooan_a2r_t23n_sc1a4t_ssv6355.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o jooan-a2r-u/jooan-a2r-u-ssv6355.zip sd.img
rm sd.img
}

do_jooan_a6m_u() {
echo " ################### Let's create Jooan a6m-U Installers"
echo " #### Altobeam"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-jooan_a6m_t23n_sc1a4t_atbm6012bx.bin
mv thingino-jooan_a6m_t23n_sc1a4t_atbm6012bx.bin autoupdate-full.bin

cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
#add mmc recovery
close_image
zip -o jooan-a6m-u/jooan-a6m-u-altobeam-6012bx.zip sd.img
rm sd.img

echo " #### SSV"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-jooan_a6m_t23n_sc1a4t_ssv6355.bin
mv thingino-jooan_a6m_t23n_sc1a4t_ssv6355.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o jooan-a6m-u/jooan-a6m-u-ssv6355.zip sd.img
rm sd.img
}


do_galayou_g7() {
echo " #### Galayou G7"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-galayou_g7_t23n_sc2336_atbm6012bx.bin
mv thingino-galayou_g7_t23n_sc2336_atbm6012bx.bin  autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o galayou-g7/galayou-g7.zip sd.img
rm sd.img
}

do_aoqee_c1() {
echo " #### aoqee-c1"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-aoqee_c1_t23n_sc2331_atbm6062cu.bin
mv thingino-aoqee_c1_t23n_sc2331_atbm6062cu.bin  v4_all.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o aoqee-c1/aoqee_c1_t23n_sc2331.zip sd.img
rm sd.img
}

do_galayou_g2() {
echo " #### Galayou G2"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-galayou_g2_t23n_sc2336_atbm6012bx.bin
mv thingino-galayou_g2_t23n_sc2336_atbm6012bx.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o galayou-g2/galayou-g2-2k.zip sd.img
rm sd.img
}

do_tapo_c100() {
echo " #### tapo-c100 T23"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-tplink_tapo_c100_t23n_sc2336p_wq9001.bin
mv thingino-tplink_tapo_c100_t23n_sc2336p_wq9001.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t23n_msc0.bin
close_image
zip -o tapo-c100/tapo-c100-t23.zip sd.img
rm sd.img

echo " #### tapo c-100 T31"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-tplink_tapo_c100_t31l_sc2336_rtl8188ftv.bin
mv thingino-tplink_tapo_c100_t31l_sc2336_rtl8188ftv.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t31_msc0_lite.bin
close_image
zip -o tapo-c100/tapo-c100-t31.zip sd.img
rm sd.img


}

do_vanhua_h53e() {
echo " #### Vanhua h53e"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-vanhua_h53e_t31x_gc4023_eth_rtl8188ftv.bin
mv thingino-vanhua_h53e_t31x_gc4023_eth_rtl8188ftv.bin autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t31_msc0_lite.bin
close_image
zip -o vanhua-h53e/vanhua-h53e.zip sd.img
rm sd.img
}

#thingino-szt_ct213_t23n_gc1084_atbm6012b.bin
# this is being developed still
#do_szt_ct213() {
#echo " #### szt-ct213"
#new_image
#cd ${WD}/mnt
#get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-szt_ct213_t23n_gc1084_atbm6012b.bin
#mv thingino-szt_ct213_t23n_gc1084_atbm6012b.bin  autoupdate-full.bin
#cd ${WD}
#add_uboot u-boot-isvp_t23n_msc0.bin
#close_image
#zip -o szt-ct213/szt-ct213.zip sd.img
#rm sd.img
#}


do_galayou_y4() {
echo " #### galayou y4"
new_image
cd ${WD}/mnt
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-galayou_y4_t31l_sc2336_atbm6032.bin
mv thingino-galayou_y4_t31l_sc2336_atbm6032.bin  autoupdate-full.bin
cd ${WD}
add_uboot u-boot-isvp_t31_msc0_lite.bin
close_image
zip -o wansview-w7/galayou-y4-t31l-sc2336-atbm6032.zip sd.img
rm sd.img
}

do_h3c_c2041() {
echo " ################### Let's create a h3c c2041 install image"
new_image

#add old uboot that fits to 256k mtd0
cp ${WD}/assets/uboots/thingino-h3c_c2041_t31x_jxk04_eth+rtl8188ftv.bin.uboot.sha256sum  ${WD}/mnt
cp ${WD}/assets/uboots/thingino-h3c_c2041_t31x_jxk04_eth+rtl8188ftv.bin.uboot  ${WD}/mnt

cd ${WD}/mnt/
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-h3c_c2041_t31x_jxk04_eth+rtl8188ftv.bin.sha256sum
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-h3c_c2041_t31x_jxk04_eth+rtl8188ftv.bin
cp ${WD}/assets/h3c.sh  ${WD}/mnt
mkdir -p ${WD}/mnt/update/fireware/h3c_product_type/
echo "busybox telnetd -l /bin/sh &" >> ${WD}/mnt/update/fireware/update.sh
echo "sh /mnt/sd_card/h3c.sh >> /mnt/sd_card/h3clog &" >> ${WD}/mnt/update/fireware/update.sh

#enable flash
sed -i 's/backup_only=1/backup_only=0/' ${WD}/mnt/h3c.sh

cd ${WD}
add_uboot u-boot-isvp_t31_msc0.bin
close_image
zip -o h3c-c2041/h3c-c2041-sd.zip sd.img
rm sd.img
}

do_h3c_tc2100() {
echo " ################### Let's create a h3c tc2100 install image"
new_image

#add old uboot that fits to 256k mtd0
cp ${WD}/assets/uboots/thingino-h3c_tc2100_t31n_jxq03_eth+ssv6155.bin.uboot.sha256sum  ${WD}/mnt
cp ${WD}/assets/uboots/thingino-h3c_tc2100_t31n_jxq03_eth+ssv6155.bin.uboot  ${WD}/mnt

cd ${WD}/mnt/
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-h3c_tc2100_t31n_jxq03_eth+rtl8188ftv.bin.sha256sum
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-h3c_tc2100_t31n_jxq03_eth+rtl8188ftv.bin
cp ${WD}/assets/h3c.sh  ${WD}/mnt
mkdir -p ${WD}/mnt/update/fireware/h3c_product_type/
echo "busybox telnetd -l /bin/sh &" >> ${WD}/mnt/update/fireware/update.sh
echo "sh /mnt/sd_card/h3c.sh >> /mnt/sd_card/h3clog &" >> ${WD}/mnt/update/fireware/update.sh

#enable flash
sed -i 's/backup_only=1/backup_only=0/' ${WD}/mnt/h3c.sh

cd ${WD}
add_uboot u-boot-isvp_t31_msc0.bin
close_image
zip -o h3c-tc2100/h3c-tc2100-sd.zip sd.img
rm sd.img
}

do_elife_etn3431hdw() {
echo " ################### Let's create a e-life et-n3431h-dw install image"
new_image

cd ${WD}/mnt/
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-elife_etn3431hdw_t31x_os03b10_ssv6155.bin.sha256sum
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-elife_etn3431hdw_t31x_os03b10_ssv6155.bin

#add files
cp ${WD}/assets/jooan.sh  ${WD}/mnt
wget -O busybox_static https://github.com/gtxaspec/wyze-neos-upgrade/raw/refs/heads/master/initramfs/bin/busybox
wget https://github.com/themactep/thingino-firmware/raw/refs/heads/master/scripts/uniflasher.sh
touch ${WD}/mnt/debug

#create upload file
cd ${WD}/tmp
git clone https://github.com/0x0000z3r0/jooan.git
cp ${WD}/assets/jooan_web_upgrade.sh ${WD}/tmp/jooan/generator/upgrade.sh
cd ${WD}/tmp/jooan/generator/
rm ./seg_last.sqfs
mksquashfs ./upgrade.sh ./seg_last.sqfs -comp xz
touch input_fw
./jooan-package input_fw seg_last.sqfs jooan.fw
cp ./jooan.fw ${WD}/mnt/upload.me
rm -rf ${WD}/tmp/*
cd ${WD}
echo "upload upload.me to http://CAMERA_IP/apcam/adm/upload_firmware_test.asp or some other links u find in etc/webs/apcam/adm/" > ${WD}/mnt/readme

#enable flash
sed -i 's/backup_only=1/backup_only=0/' ${WD}/mnt/jooan.sh

cd ${WD}
add_uboot u-boot-isvp_t31_msc0.bin
close_image
zip -o elife-etn3431hdw/elife-etn3431hdw-sd.zip sd.img
rm sd.img
}

do_360_ap6pcm03() {
echo " ################### Let's create a 360 ap6pcm03 install image"
new_image

cd ${WD}/tmp
unzip -o ../assets/360-t31-initramfs-sd.zip
cd ${WD}/tmp/initramfs_files

get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-360_ap6pcm03_t31x_gc4653_eth+atbm6031.bin.sha256sum
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-360_ap6pcm03_t31x_gc4653_eth+atbm6031.bin

#thingino_image=$(ls thingino-*)
#size=$(binwalk --include='squashfs' thingino-* |tr ',' '\n' |grep " size" |tr ':' '\n' |grep bytes |tr ' ' '\0' |tr 'b' '\n' |head -n 1)
#blocksize=$(binwalk --include='squashfs' thingino-* |tr ',' '\n' |grep " blocksize" |tr ':' '\n' |grep bytes |tr ' ' '\0' |tr 'b' '\n' |head -n 1)
#start=$(binwalk --include='squashfs' thingino-* |cut -d\  -f1 |tr '-' '\0')
#start=$(echo $start |tr ' ' '\n' |tail -n1)
#rm ./squash
#dd if=$thingino_image of=squash bs=1 skip=$start count=$(($blocksize*($size/$blocksize +1)))
cp ${WD}/assets/360-ap6pcm03.sh ${WD}/tmp/initramfs_files/initramfsrun.sh


mv ${WD}/tmp/initramfs_files/ ${WD}/mnt/initramfs_files/
mv ${WD}/tmp/uImage.uvc ${WD}/mnt/uImage.uvc

#enable flash
sed -i 's/backup_only=1/backup_only=0/' ${WD}/mnt/initramfs_files/initramfsrun.sh

cd ${WD}
add_uboot u-boot-isvp_t31_msc0_ddr128M.bin
close_image
zip -o 360-ap6pcm03/360-ap6pcm03-sd.zip sd.img
rm sd.img
}

do_360_k7ts() {
echo " ################### Let's create a 360 k7ts install image"
new_image

cd ${WD}/tmp
unzip -o ../assets/motu-360-k7ts-initramfs-sd.zip
cd ${WD}/tmp/initramfs_files

get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-360_k7ts_t41nq_gc4023_eth.bin.sha256sum
get_asset https://github.com/themactep/thingino-firmware/releases/latest/download/thingino-360_k7ts_t41nq_gc4023_eth.bin

cp ${WD}/assets/360-k7ts.sh ${WD}/tmp/initramfs_files/initramfsrun.sh

mv ${WD}/tmp/initramfs_files/ ${WD}/mnt/initramfs_files/
mv ${WD}/tmp/update.mtpt ${WD}/mnt/update.mtpt
mv ${WD}/tmp/motu-t41-nand.uImage ${WD}/mnt/motu-t41-nand.uImage
echo "Press the reset button when connected to power." >> ${WD}/mnt/read.me
echo "You might need to try two times." >> ${WD}/mnt/read.me
echo "Don't use the update.mtpt on spi-nor devices, it will brick the device." >> ${WD}/mnt/read.me
echo "The update.mtpt overwrite the uboot env in nand to boot motu-t41-nand.uImage for flashing and backup." >> ${WD}/mnt/read.me


#enable flash
sed -i 's/backup_only=1/backup_only=0/' ${WD}/mnt/initramfs_files/initramfsrun.sh

cd ${WD}
#add_uboot u-boot-isvp_t41_msc0_ddr128M.bin
close_image
zip -o 360-k7ts/360-k7ts-sd.zip sd.img
rm sd.img
}

do_diagnostics() {
echo " ### diag"
new_image
cd ${WD}/mnt
cp ${WD}/assets/runonce.sh .
cd ${WD}
close_image
zip -o diagnostics/diagnostics.zip sd.img
rm sd.img
}

make_clean() {
rm tmp/*
}

make_all() {
for DO in $(grep "()" $0  | grep "^do_" | cut -f 1 -d '(')
do
	$DO
done
}

# Start
#set -x
if [ "$1" = "" ]
then
	echo "Usage:"
	echo "$0 [command]"
	echo "Available commands:"
	echo "all: build all images"
	echo "clean: remove all cached assets"
	echo 
	echo "Or, specify a target:"
	grep "()" $0  | grep "^do_" | cut -f 1 -d '(' | cut -b 4-
	exit
elif [ "$1" = "clean" ]
then
	make_clean
elif [ "$1" = "all" ]
then
	make_all
	cleanup
else
	DO="do_${1}"
	$DO
	cleanup
fi
